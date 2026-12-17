using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.Win32;

namespace Wcm.Windows {
    /// <summary>
    /// A registry location that holds the class keys (such as <c>*</c> and <c>Directory</c>)
    /// for one <see cref="MenuScope"/>.
    /// </summary>
    public sealed class MenuRegistryRoot {
        public RegistryHive Hive { get; private set; }
        public string SubKey { get; private set; }

        public MenuRegistryRoot(RegistryHive hive, string subKey) {
            if (!HiveNames.ContainsKey(hive)) throw new ArgumentOutOfRangeException("hive", "Unsupported registry hive.");
            string normalized = (subKey ?? String.Empty).Trim('\\');
            if (normalized.Split('\\').Any(part => part == "." || part == "..") ||
                (normalized.Length != 0 && normalized.Split('\\').Any(String.IsNullOrWhiteSpace))) {
                throw new ArgumentException("Invalid registry subkey '" + subKey + "'.", "subKey");
            }
            Hive = hive;
            SubKey = normalized;
        }

        /// <summary>The merged <c>HKEY_CLASSES_ROOT</c> view.</summary>
        public static MenuRegistryRoot ClassesRoot { get { return new MenuRegistryRoot(RegistryHive.ClassesRoot, null); } }
        /// <summary><c>HKEY_CURRENT_USER\Software\Classes</c>.</summary>
        public static MenuRegistryRoot CurrentUserClasses { get { return new MenuRegistryRoot(RegistryHive.CurrentUser, "Software\\Classes"); } }
        /// <summary><c>HKEY_LOCAL_MACHINE\Software\Classes</c>.</summary>
        public static MenuRegistryRoot LocalMachineClasses { get { return new MenuRegistryRoot(RegistryHive.LocalMachine, "Software\\Classes"); } }

        /// <summary>The PowerShell provider path of this root, such as <c>Registry::HKEY_CLASSES_ROOT</c>.</summary>
        public string ProviderPath {
            get { return "Registry::" + HiveNames[Hive] + (SubKey.Length == 0 ? String.Empty : "\\" + SubKey); }
        }

        internal RegistryStore CreateStore(RegistryTransaction transaction) {
            return new RegistryStore(Hive, SubKey, transaction);
        }

        static readonly Dictionary<RegistryHive, string> HiveNames = new Dictionary<RegistryHive, string> {
            { RegistryHive.ClassesRoot, "HKEY_CLASSES_ROOT" },
            { RegistryHive.CurrentUser, "HKEY_CURRENT_USER" },
            { RegistryHive.LocalMachine, "HKEY_LOCAL_MACHINE" },
            { RegistryHive.Users, "HKEY_USERS" }
        };
    }

    /// <summary>A resolved item: its logical identity, store-relative path and registry store.</summary>
    internal sealed class MenuLocation {
        internal MenuTarget Target;
        internal MenuScope Scope;
        internal string KeyPath;
        internal string Path;
        internal string RegistryPath;
        internal RegistryStore Store;
    }

    /// <summary>The registry root used for each scope.</summary>
    internal sealed class MenuRoots {
        readonly MenuRegistryRoot effective;
        readonly MenuRegistryRoot currentUser;
        readonly MenuRegistryRoot localMachine;

        internal MenuRoots(MenuRegistryRoot effective, MenuRegistryRoot currentUser, MenuRegistryRoot localMachine) {
            if (effective == null) throw new ArgumentNullException("effective");
            if (currentUser == null) throw new ArgumentNullException("currentUser");
            if (localMachine == null) throw new ArgumentNullException("localMachine");
            this.effective = effective;
            this.currentUser = currentUser;
            this.localMachine = localMachine;
        }

        internal static MenuRoots Standard() {
            return new MenuRoots(MenuRegistryRoot.ClassesRoot, MenuRegistryRoot.CurrentUserClasses, MenuRegistryRoot.LocalMachineClasses);
        }

        internal MenuRegistryRoot For(MenuScope scope) {
            switch (scope) {
                case MenuScope.Effective: return effective;
                case MenuScope.CurrentUser: return currentUser;
                case MenuScope.LocalMachine: return localMachine;
                default: throw new ArgumentOutOfRangeException("scope");
            }
        }

        /// <summary>Resolves a normalized key path (empty for the target's class key).</summary>
        internal MenuLocation Locate(MenuTarget target, MenuScope scope, string keyPath, RegistryTransaction transaction) {
            string path = TargetRoot(target);
            if (!String.IsNullOrEmpty(keyPath)) path += "\\shell\\" + keyPath.Replace("\\", "\\shell\\");
            MenuRegistryRoot root = For(scope);
            return new MenuLocation {
                Target = target,
                Scope = scope,
                KeyPath = keyPath ?? String.Empty,
                Path = path,
                RegistryPath = root.ProviderPath + "\\" + path,
                Store = root.CreateStore(transaction)
            };
        }

        internal static string TargetRoot(MenuTarget target) {
            switch (target) {
                case MenuTarget.File: return "*";
                case MenuTarget.Directory: return "Directory";
                case MenuTarget.Desktop: return "Directory\\Background";
                case MenuTarget.Drive: return "Drive";
                default: throw new ArgumentOutOfRangeException("target");
            }
        }
    }
}
