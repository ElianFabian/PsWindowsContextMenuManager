using System;
using System.Diagnostics;
using System.IO;
using Microsoft.Win32;

namespace Wcm.Windows {
    /// <summary>Opens Registry Editor at a key. It never runs the item's command.</summary>
    public static class RegistryEditorLauncher {
        const string SettingsPath = "Software\\Microsoft\\Windows\\CurrentVersion\\Applets\\Regedit";
        static readonly string[] Hives = {
            "HKEY_CLASSES_ROOT", "HKEY_CURRENT_CONFIG", "HKEY_CURRENT_USER", "HKEY_LOCAL_MACHINE", "HKEY_USERS"
        };

        /// <summary>
        /// Opens a separate Registry Editor window at a key such as <c>HKEY_CURRENT_USER\Software</c>
        /// (a <c>Registry::</c> prefix is accepted). It sets Regedit's per-user <c>LastKey</c>.
        /// </summary>
        public static void Open(string registryPath) {
            ProcessStartInfo startInfo = CreateStartInfo();
            SetLastKey(registryPath);
            using (Process.Start(startInfo)) { }
        }

        /// <summary>Stores the key Regedit opens at next, in <c>HKCU\...\Applets\Regedit\LastKey</c>.</summary>
        public static void SetLastKey(string registryPath) {
            string path = Normalize(registryPath);
            using (RegistryKey settings = Registry.CurrentUser.CreateSubKey(SettingsPath)) {
                if (settings == null) throw new IOException("Could not open Regedit user settings.");
                settings.SetValue("LastKey", "Computer\\" + path, RegistryValueKind.String);
                settings.Flush();
            }
        }

        /// <summary>The process that opens a separate Registry Editor window (<c>regedit.exe /m</c>).</summary>
        public static ProcessStartInfo CreateStartInfo() {
            string regedit = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "regedit.exe");
            if (!File.Exists(regedit)) throw new FileNotFoundException("Registry Editor (regedit.exe) was not found.", regedit);
            return new ProcessStartInfo(regedit, "/m") { UseShellExecute = true };
        }

        static string Normalize(string registryPath) {
            string path = registryPath ?? String.Empty;
            const string prefix = "Registry::";
            if (path.StartsWith(prefix, StringComparison.OrdinalIgnoreCase)) path = path.Substring(prefix.Length);
            string hive = path.Split('\\')[0];
            if (Array.IndexOf(Hives, hive.ToUpperInvariant()) < 0) {
                throw new ArgumentException("The registry path must begin with a supported HKEY root.", "registryPath");
            }
            return path;
        }
    }
}
