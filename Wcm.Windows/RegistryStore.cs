using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32;
using Microsoft.Win32.SafeHandles;

namespace Wcm.Windows {
    public sealed class RegistryTransaction : IDisposable {
        internal readonly SafeFileHandle Handle;
        public RegistryTransaction() {
            Handle = Native.CreateTransaction(IntPtr.Zero, IntPtr.Zero, 0, 0, 0, 0, "Wcm menu update");
            if (Handle.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error());
        }
        public void Commit() {
            if (!Native.CommitTransaction(Handle)) throw new Win32Exception(Marshal.GetLastWin32Error());
        }
        // Closing the last handle to an uncommitted transaction rolls it back.
        public void Dispose() { Handle.Dispose(); }
    }

    public sealed class RegistryValueData {
        public RegistryValueKind Kind { get; private set; }
        public object Data { get; private set; }
        internal RegistryValueData(RegistryValueKind kind, object data) { Kind = kind; Data = data; }
    }

    public sealed class RegistryKeyData {
        public Dictionary<string, RegistryValueData> Values { get; private set; }
        public string[] Children { get; private set; }
        internal RegistryKeyData(RegistryKey key) {
            Values = new Dictionary<string, RegistryValueData>(StringComparer.OrdinalIgnoreCase);
            Children = key.GetSubKeyNames();
            foreach (string name in key.GetValueNames()) {
                Values.Add(name, new RegistryValueData(key.GetValueKind(name),
                    key.GetValue(name, null, RegistryValueOptions.DoNotExpandEnvironmentNames)));
            }
        }
    }

    // Every mutation, including validation and cross-scope moves, uses one KTM transaction.
    public sealed class RegistryStore {
        readonly RegistryHive hive;
        readonly string anchor;
        readonly RegistryTransaction transaction;
        const int ReadAccess = 0x20019;
        const int ReadWriteAccess = ReadAccess | 0x20006;
        const int View64 = 0x0100;
        public RegistryStore(RegistryHive hive, string anchor, RegistryTransaction transaction) {
            this.hive = hive;
            this.anchor = anchor;
            this.transaction = transaction;
        }

        static void Check(int result, string path) {
            if (result != 0) throw new Win32Exception(result, path + ": " + new Win32Exception(result).Message);
        }
        void RequireTransaction() {
            if (transaction == null || hive == RegistryHive.ClassesRoot)
                throw new InvalidOperationException("A physical registry transaction is required.");
        }

        RegistryKey OpenForRead(SafeRegistryHandle root, string path) {
            RegistryKey current = null;
            if (anchor.Length != 0) {
                SafeRegistryHandle baseHandle;
                int status = Native.RegOpenKeyEx(root, anchor, 0, ReadAccess | View64, out baseHandle);
                if (status == 2 || status == 3) return null;
                Check(status, anchor);
                current = RegistryKey.FromHandle(baseHandle, RegistryView.Registry64);
            }
            try {
                foreach (string part in path.Split('\\')) {
                    SafeRegistryHandle child;
                    int status = Native.RegOpenKeyEx(current == null ? root : current.Handle, part, 8, ReadAccess | View64,
                        out child); // REG_OPTION_OPEN_LINK opens the link itself.
                    if (status == 2 || status == 3) return null;
                    Check(status, path);
                    if (current != null) current.Dispose();
                    current = RegistryKey.FromHandle(child, RegistryView.Registry64);
                    int kind, size = 0;
                    status = Native.RegQueryValueEx(child, "SymbolicLinkValue", IntPtr.Zero,
                        out kind, IntPtr.Zero, ref size);
                    if (status == 0 && kind == 6) return null; // REG_LINK
                    if (status != 2) Check(status, path);
                }
                RegistryKey result = current;
                current = null;
                return result;
            } finally { if (current != null) current.Dispose(); }
        }

        RegistryKey OpenKey(string path, bool writable, bool create, bool exclusive) {
            if (writable || create) RequireTransaction();
            int access = (writable ? ReadWriteAccess : ReadAccess) | View64;
            // A predefined hive is a borrowed pseudo-handle. RegistryKey.Handle can
            // reopen such a hive with write access even for a read-only operation.
            using (var root = new SafeRegistryHandle(new IntPtr((int)hive), false)) {
                if (transaction == null) return OpenForRead(root, path);
                // The trusted Classes anchor can be a Windows-provided link (notably HKCU).
                // Compare native names below it so a registry link cannot redirect a write.
                SafeRegistryHandle baseHandle;
                int status = Native.RegOpenKeyTransacted(root, anchor, 0, ReadAccess | View64,
                    out baseHandle, transaction.Handle, IntPtr.Zero);
                if (status == 2 || status == 3) {
                    if (!create) return null;
                    int disposition;
                    status = Native.RegCreateKeyTransacted(root, anchor, 0, null, 0, ReadAccess | View64,
                        IntPtr.Zero, out baseHandle, out disposition, transaction.Handle, IntPtr.Zero);
                }
                Check(status, anchor);
                using (baseHandle) {
                    string expectedName = Native.KeyName(baseHandle) + "\\" + path;
                    SafeRegistryHandle handle;
                    if (create) {
                        int disposition;
                        status = Native.RegCreateKeyTransacted(baseHandle, path, 0, null, 0, access,
                            IntPtr.Zero, out handle, out disposition, transaction.Handle, IntPtr.Zero);
                        Check(status, path);
                        if (exclusive && disposition != 1) {
                            handle.Dispose();
                            throw new IOException("Destination already exists: " + path);
                        }
                    } else {
                        status = Native.RegOpenKeyTransacted(baseHandle, path, 0, access, out handle,
                            transaction.Handle, IntPtr.Zero);
                        if (status == 2 || status == 3) return null;
                        Check(status, path);
                    }
                    try {
                        if (!String.Equals(expectedName, Native.KeyName(handle), StringComparison.OrdinalIgnoreCase))
                            throw new IOException("Registry path redirects through a link: " + path);
                        return RegistryKey.FromHandle(handle, RegistryView.Registry64);
                    } catch { handle.Dispose(); throw; }
                }
            }
        }

        public RegistryKeyData Read(string path) {
            using (RegistryKey key = OpenKey(path, false, false, false))
                return key == null ? null : new RegistryKeyData(key);
        }
        public void Create(string path, bool exclusive) {
            using (OpenKey(path, true, true, exclusive)) { }
        }
        public void Set(string path, string name, object value, RegistryValueKind kind) {
            using (RegistryKey key = Required(path)) key.SetValue(name, value, kind);
        }
        public void Clear(string path, string name) {
            using (RegistryKey key = Required(path)) key.DeleteValue(name, false);
        }
        RegistryKey Required(string path) {
            RegistryKey key = OpenKey(path, true, false, false);
            if (key == null) throw new IOException("Registry key disappeared: " + path);
            return key;
        }
        public void DeleteLeaf(string path) {
            RequireTransaction();
            int split = path.LastIndexOf('\\');
            if (split < 1) throw new ArgumentException("Expected a child key.");
            using (RegistryKey parent = OpenKey(path.Substring(0, split), false, false, false)) {
                if (parent == null) throw new IOException("Missing parent of " + path);
                Check(Native.RegDeleteKeyTransacted(parent.Handle, path.Substring(split + 1), View64, 0,
                    transaction.Handle, IntPtr.Zero), path);
            }
        }
    }

    internal static class Native {
        [DllImport("KtmW32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        internal static extern SafeFileHandle CreateTransaction(IntPtr attributes, IntPtr guid, int options,
            int isolation, int flags, int timeout, string description);
        [DllImport("KtmW32.dll", SetLastError = true)]
        internal static extern bool CommitTransaction(SafeFileHandle tx);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        internal static extern int RegOpenKeyEx(SafeRegistryHandle parent, string name, int options,
            int access, out SafeRegistryHandle result);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        internal static extern int RegQueryValueEx(SafeRegistryHandle key, string name, IntPtr reserved,
            out int type, IntPtr data, ref int size);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        internal static extern int RegOpenKeyTransacted(SafeRegistryHandle parent, string name, int options,
            int access, out SafeRegistryHandle result, SafeFileHandle tx, IntPtr reserved);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        internal static extern int RegCreateKeyTransacted(SafeRegistryHandle parent, string name, int reserved,
            string keyClass, int options, int access, IntPtr security, out SafeRegistryHandle result,
            out int disposition, SafeFileHandle tx, IntPtr extended);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        internal static extern int RegDeleteKeyTransacted(SafeRegistryHandle parent, string name, int view,
            int reserved, SafeFileHandle tx, IntPtr extended);
        [DllImport("ntdll.dll")]
        static extern int NtQueryKey(SafeRegistryHandle key, int infoClass, IntPtr buffer, int size, out int used);
        internal static string KeyName(SafeRegistryHandle key) {
            int size;
            NtQueryKey(key, 3, IntPtr.Zero, 0, out size); // KeyNameInformation
            if (size < 4) throw new IOException("Cannot resolve physical registry key.");
            IntPtr buffer = Marshal.AllocHGlobal(size);
            try {
                if (NtQueryKey(key, 3, buffer, size, out size) != 0)
                    throw new IOException("Cannot resolve physical registry key.");
                return Marshal.PtrToStringUni(IntPtr.Add(buffer, 4), Marshal.ReadInt32(buffer) / 2);
            } finally { Marshal.FreeHGlobal(buffer); }
        }
    }
}
