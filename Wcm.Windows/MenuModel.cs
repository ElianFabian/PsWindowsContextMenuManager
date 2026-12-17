using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using Microsoft.Win32;

namespace Wcm.Windows {
    /// <summary>The Explorer object a menu item is registered for.</summary>
    public enum MenuTarget {
        /// <summary>Files (<c>*</c>).</summary>
        File,
        /// <summary>Folders (<c>Directory</c>).</summary>
        Directory,
        /// <summary>Folder and desktop backgrounds (<c>Directory\Background</c>).</summary>
        Desktop,
        /// <summary>Drives (<c>Drive</c>).</summary>
        Drive
    }

    /// <summary>The registry view a menu item is read from or written to.</summary>
    public enum MenuScope {
        /// <summary>The merged <c>HKEY_CLASSES_ROOT</c> view. Read-only.</summary>
        Effective,
        /// <summary><c>HKEY_CURRENT_USER\Software\Classes</c>.</summary>
        CurrentUser,
        /// <summary><c>HKEY_LOCAL_MACHINE\Software\Classes</c>.</summary>
        LocalMachine
    }

    /// <summary>The kind of a supported menu item.</summary>
    public enum MenuItemType {
        /// <summary>A verb with a <c>command</c> subkey.</summary>
        Command,
        /// <summary>A local cascading menu with a <c>shell</c> subkey.</summary>
        Group
    }

    /// <summary>How a command is activated for a multiple selection (the Shell's <c>MultiSelectModel</c>).</summary>
    public enum MenuSelectionMode {
        /// <summary><c>Single</c>: the verb is shown for one selected item only.</summary>
        Single,
        /// <summary><c>Player</c>: one activation for the whole selection.</summary>
        Batch,
        /// <summary><c>Document</c>: one activation per selected item.</summary>
        PerItem
    }

    /// <summary>Where Explorer places a root menu item.</summary>
    public enum MenuPosition {
        Top,
        Bottom
    }

    /// <summary>A read-only snapshot of a supported Windows context-menu item.</summary>
    public sealed class ContextMenuItem {
        public MenuTarget Target { get; private set; }
        public MenuItemType Type { get; private set; }
        public string Key { get; private set; }
        public string KeyPath { get; private set; }
        public string ParentKeyPath { get; private set; }
        public string Name { get; private set; }
        public MenuScope Scope { get; private set; }
        public string RegistryPath { get; private set; }
        public string IconPath { get; private set; }
        public string Position { get; private set; }
        public string AppliesTo { get; private set; }
        public bool IsExtended { get; private set; }
        public bool ShowUacShield { get; private set; }
        public MenuSelectionMode? SelectionMode { get; private set; }
        public string Command { get; private set; }
        public int ChildCount { get; private set; }

        /// <summary>
        /// Registry values on the item's key that are not managed by the item properties above,
        /// keyed by value name (case-insensitive). The dictionary is read-only.
        /// </summary>
        public IDictionary<string, RegistryValueData> AdditionalValues { get; private set; }

        internal ContextMenuItem(
            MenuTarget target,
            MenuScope scope,
            string keyPath,
            string registryPath,
            MenuItemType type,
            string name,
            string iconPath,
            string position,
            string appliesTo,
            bool isExtended,
            bool showUacShield,
            MenuSelectionMode? selectionMode,
            string command,
            int childCount,
            IDictionary<string, RegistryValueData> additionalValues) {
            Target = target;
            Scope = scope;
            Type = type;
            KeyPath = keyPath;
            Key = MenuKeyPath.GetLeaf(keyPath);
            ParentKeyPath = MenuKeyPath.GetParent(keyPath);
            RegistryPath = registryPath;
            Name = name;
            IconPath = iconPath;
            Position = position;
            AppliesTo = appliesTo;
            IsExtended = isExtended;
            ShowUacShield = showUacShield;
            SelectionMode = selectionMode;
            Command = command;
            ChildCount = childCount;
            AdditionalValues = new ReadOnlyDictionary<string, RegistryValueData>(
                new Dictionary<string, RegistryValueData>(additionalValues, StringComparer.OrdinalIgnoreCase));
        }

        /// <summary>Returns the additional registry values, sorted by name.</summary>
        public IList<MenuItemRegistryValue> GetRegistryValues() {
            return AdditionalValues
                .OrderBy(entry => entry.Key, StringComparer.OrdinalIgnoreCase)
                .Select(entry => new MenuItemRegistryValue(this, entry.Key, entry.Value))
                .ToList();
        }

        /// <summary>
        /// Returns one additional registry value. Throws <see cref="ArgumentException"/> for a name
        /// managed by the item properties and <see cref="KeyNotFoundException"/> when it does not exist.
        /// </summary>
        public MenuItemRegistryValue GetRegistryValue(string name) {
            MenuRegistryValues.ValidateAdditionalName(name);
            RegistryValueData data;
            if (!AdditionalValues.TryGetValue(name, out data)) {
                throw new KeyNotFoundException("Additional registry value '" + name + "' does not exist on '" + KeyPath + "'.");
            }
            return new MenuItemRegistryValue(this, name, data);
        }
    }

    /// <summary>An additional registry value stored on a supported menu item's key.</summary>
    public sealed class MenuItemRegistryValue {
        public MenuTarget Target { get; private set; }
        public MenuItemType Type { get; private set; }
        public MenuScope Scope { get; private set; }
        public string KeyPath { get; private set; }
        public string RegistryPath { get; private set; }
        public string Name { get; private set; }
        public RegistryValueKind Kind { get; private set; }

        /// <summary>
        /// The value data: <see cref="string"/>, <see cref="uint"/> (DWord), <see cref="ulong"/> (QWord),
        /// <see cref="T:string[]"/> (MultiString) or <see cref="T:byte[]"/> (Binary).
        /// </summary>
        public object Value { get; private set; }

        internal MenuItemRegistryValue(ContextMenuItem item, string name, RegistryValueData data) {
            Target = item.Target;
            Type = item.Type;
            Scope = item.Scope;
            KeyPath = item.KeyPath;
            RegistryPath = item.RegistryPath;
            Name = name;
            Kind = data.Kind;
            Value = MenuRegistryValues.FromRegistryData(data);
        }
    }
}
