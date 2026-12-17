using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Microsoft.Win32;

namespace Wcm.Windows {
    /// <summary>
    /// The properties to change on an item. A property that is never assigned is left as it is.
    /// Assigning null (or an empty <see cref="IconPath"/>) removes the property; assigning
    /// false to <see cref="Extended"/> or <see cref="ShowUacShield"/> clears that marker.
    /// </summary>
    public sealed class MenuItemChanges {
        enum Field { Name, Command, IconPath, Position, Extended, SelectionMode, AppliesTo, ShowUacShield }

        readonly HashSet<Field> assigned = new HashSet<Field>();
        string name, command, iconPath;
        MenuPosition? position;
        bool extended, showUacShield;
        MenuSelectionMode? selectionMode;
        MenuCondition appliesTo;

        /// <summary>The label (the default value of a command key, <c>MUIVerb</c> of a group).</summary>
        public string Name { get { return name; } set { name = value; assigned.Add(Field.Name); } }
        /// <summary>The command line (commands only).</summary>
        public string Command { get { return command; } set { command = value; assigned.Add(Field.Command); } }
        /// <summary>The <c>Icon</c> value; null or empty removes it.</summary>
        public string IconPath { get { return iconPath; } set { iconPath = value; assigned.Add(Field.IconPath); } }
        /// <summary>The <c>Position</c> value (root items only); null removes it.</summary>
        public MenuPosition? Position { get { return position; } set { position = value; assigned.Add(Field.Position); } }
        /// <summary>Whether the item needs Shift (root items only).</summary>
        public bool Extended { get { return extended; } set { extended = value; assigned.Add(Field.Extended); } }
        /// <summary>The <c>MultiSelectModel</c> (commands only); null removes it.</summary>
        public MenuSelectionMode? SelectionMode { get { return selectionMode; } set { selectionMode = value; assigned.Add(Field.SelectionMode); } }
        /// <summary>The <c>AppliesTo</c> condition; null removes it.</summary>
        public MenuCondition AppliesTo { get { return appliesTo; } set { appliesTo = value; assigned.Add(Field.AppliesTo); } }
        /// <summary>The <c>HasLUAShield</c> marker (commands only). It shows an indicator; it does not elevate.</summary>
        public bool ShowUacShield { get { return showUacShield; } set { showUacShield = value; assigned.Add(Field.ShowUacShield); } }

        public bool IsNameSet { get { return assigned.Contains(Field.Name); } }
        public bool IsCommandSet { get { return assigned.Contains(Field.Command); } }
        public bool IsIconPathSet { get { return assigned.Contains(Field.IconPath); } }
        public bool IsPositionSet { get { return assigned.Contains(Field.Position); } }
        public bool IsExtendedSet { get { return assigned.Contains(Field.Extended); } }
        public bool IsSelectionModeSet { get { return assigned.Contains(Field.SelectionMode); } }
        public bool IsAppliesToSet { get { return assigned.Contains(Field.AppliesTo); } }
        public bool IsShowUacShieldSet { get { return assigned.Contains(Field.ShowUacShield); } }
    }

    /// <summary>
    /// A validated change that has not been written yet. <see cref="Action"/> and <see cref="Target"/>
    /// describe it for a confirmation or preview. <see cref="Commit"/> writes it in one registry
    /// transaction; disposing without committing discards it.
    /// </summary>
    public sealed class PendingMenuChange<TResult> : IDisposable {
        readonly RegistryTransaction transaction;
        readonly Func<TResult> apply;
        bool finished;

        /// <summary>What the change does, such as <c>Create menu Command</c>.</summary>
        public string Action { get; private set; }
        /// <summary>The registry location it changes.</summary>
        public string Target { get; private set; }

        internal PendingMenuChange(RegistryTransaction transaction, string action, string target, Func<TResult> apply) {
            this.transaction = transaction;
            this.apply = apply;
            Action = action;
            Target = target;
        }

        /// <summary>Writes and commits the change, and returns its result.</summary>
        public TResult Commit() {
            if (finished) throw new InvalidOperationException("The change was already committed or discarded.");
            finished = true;
            try {
                TResult result = apply();
                transaction.Commit();
                return result;
            }
            finally {
                transaction.Dispose();
            }
        }

        /// <summary>Discards the change if it was not committed.</summary>
        public void Dispose() {
            finished = true;
            transaction.Dispose();
        }
    }

    /// <summary>
    /// Creates, changes, copies, moves and removes supported context-menu items, and manages their
    /// additional registry values. Each <c>Prepare…</c> method validates the request inside a new
    /// registry transaction and returns a <see cref="PendingMenuChange{TResult}"/>; nothing is written
    /// until <see cref="PendingMenuChange{TResult}.Commit"/>. Mutations need a physical scope; an
    /// existing item addressed through <see cref="MenuScope.Effective"/> resolves to the current
    /// user when the machine has no registration for it.
    /// </summary>
    public sealed class ContextMenuEditor {
        static readonly HashSet<string> ReservedVerbs = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
            "open", "opennew", "openas", "edit", "print", "printto", "runas",
            "explore", "find", "properties", "preview", "command", "shellex", "shell"
        };

        readonly MenuRoots roots;

        /// <summary>Changes the standard Windows class registrations.</summary>
        public ContextMenuEditor() : this(MenuRoots.Standard()) {
        }

        /// <summary>Changes class registrations below the given roots, for example a test fixture.</summary>
        public ContextMenuEditor(MenuRegistryRoot effective, MenuRegistryRoot currentUser, MenuRegistryRoot localMachine)
            : this(new MenuRoots(effective, currentUser, localMachine)) {
        }

        ContextMenuEditor(MenuRoots roots) {
            this.roots = roots;
        }

        /// <summary>
        /// Prepares a new command or group. <paramref name="parentKeyPath"/> is null or empty for a
        /// root item, or the path of an existing group. A command needs <see cref="MenuItemChanges.Command"/>,
        /// and every item needs <see cref="MenuItemChanges.Name"/>.
        /// </summary>
        public PendingMenuChange<ContextMenuItem> PrepareCreate(
            MenuTarget target,
            MenuScope scope,
            string parentKeyPath,
            string key,
            MenuItemType type,
            MenuItemChanges properties) {
            return Prepare(transaction => {
                if (scope == MenuScope.Effective) throw new ArgumentException("Choose a physical registry scope for a mutation.", "scope");
                MenuItemChanges changes = properties ?? new MenuItemChanges();
                if (type == MenuItemType.Command && (!changes.IsCommandSet || String.IsNullOrWhiteSpace(changes.Command))) {
                    throw new ArgumentException("A command line is required.", "properties");
                }
                if (!changes.IsNameSet) throw new ArgumentException("A name is required.", "properties");
                if (key != null && ReservedVerbs.Contains(key)) {
                    throw new ArgumentException("The key '" + key + "' is a reserved Shell verb name.", "key");
                }
                string keyPath = MenuKeyPath.Join(parentKeyPath, key);
                MenuLocation location = roots.Locate(target, scope, keyPath, transaction);
                AssertParent(location, transaction);
                if (location.Store.Read(location.Path) != null) throw new IOException("Destination already exists: " + location.RegistryPath);
                List<ValueChange> writes = FieldChanges(location, type, changes, null);
                return new PendingMenuChange<ContextMenuItem>(transaction, "Create menu " + type, location.RegistryPath, () => {
                    location.Store.Create(location.Path, true);
                    if (type == MenuItemType.Group) {
                        location.Store.Create(location.Path + "\\shell", true);
                        location.Store.Set(location.Path, "SubCommands", String.Empty, RegistryValueKind.String);
                    }
                    else {
                        location.Store.Create(location.Path + "\\command", true);
                    }
                    Write(location.Store, writes);
                    return Read(location, transaction);
                });
            });
        }

        /// <summary>Prepares a change to the assigned properties of an existing item.</summary>
        public PendingMenuChange<ContextMenuItem> PrepareUpdate(
            MenuTarget target,
            MenuScope scope,
            string keyPath,
            MenuItemChanges changes,
            MenuItemType? expectedType = null) {
            return Prepare(transaction => {
                MenuLocation location = ResolveExisting(target, scope, keyPath, transaction);
                RegistryMenuItemShape shape = RequiredShape(location, expectedType, transaction);
                List<ValueChange> writes = FieldChanges(location, shape.ItemType, changes ?? new MenuItemChanges(), shape);
                return new PendingMenuChange<ContextMenuItem>(transaction, "Update menu properties", location.RegistryPath, () => {
                    Write(location.Store, writes);
                    return Read(location, transaction);
                });
            });
        }

        /// <summary>
        /// Prepares the removal of an item. A group with children needs <paramref name="recurse"/>,
        /// and every descendant must be a supported item.
        /// </summary>
        public PendingMenuChange<object> PrepareRemove(
            MenuTarget target,
            MenuScope scope,
            string keyPath,
            bool recurse = false,
            MenuItemType? expectedType = null) {
            return Prepare(transaction => {
                MenuLocation location = ResolveExisting(target, scope, keyPath, transaction);
                RegistryMenuItemShape shape = RequiredShape(location, expectedType, transaction);
                if (shape.ItemType == MenuItemType.Group && shape.Body.Children.Length != 0 && !recurse) {
                    throw new InvalidOperationException("Removing a populated group requires Recurse.");
                }
                MenuTree tree = BuildTree(location, shape, transaction);
                return new PendingMenuChange<object>(transaction, "Remove menu item", location.RegistryPath, () => {
                    AssertTreeSnapshot(tree, location);
                    RemoveTree(tree);
                    return null;
                });
            });
        }

        /// <summary>
        /// Prepares a copy of an item and its supported descendants. The destination path includes
        /// the new key name; the target and scope default to the source's.
        /// </summary>
        public PendingMenuChange<ContextMenuItem> PrepareCopy(
            MenuTarget target,
            MenuScope scope,
            string keyPath,
            string destinationKeyPath,
            MenuTarget? destinationTarget = null,
            MenuScope? destinationScope = null,
            MenuItemType? expectedType = null) {
            return PrepareTransfer(false, target, scope, keyPath, destinationKeyPath, destinationTarget, destinationScope, expectedType);
        }

        /// <summary>Prepares a move or rename, with the same rules as <see cref="PrepareCopy"/>.</summary>
        public PendingMenuChange<ContextMenuItem> PrepareMove(
            MenuTarget target,
            MenuScope scope,
            string keyPath,
            string destinationKeyPath,
            MenuTarget? destinationTarget = null,
            MenuScope? destinationScope = null,
            MenuItemType? expectedType = null) {
            return PrepareTransfer(true, target, scope, keyPath, destinationKeyPath, destinationTarget, destinationScope, expectedType);
        }

        /// <summary>
        /// Prepares creating or replacing an additional registry value on an item. See
        /// <see cref="MenuRegistryValues.ToRegistryData"/> for the data each kind accepts.
        /// </summary>
        public PendingMenuChange<MenuItemRegistryValue> PrepareSetRegistryValue(
            MenuTarget target,
            MenuScope scope,
            string keyPath,
            string name,
            RegistryValueKind kind,
            object value,
            MenuItemType? expectedType = null) {
            return Prepare(transaction => {
                MenuLocation location = ResolveExisting(target, scope, keyPath, transaction);
                RequiredShape(location, expectedType, transaction);
                MenuRegistryValues.ValidateAdditionalName(name);
                object data = MenuRegistryValues.ToRegistryData(kind, value);
                return new PendingMenuChange<MenuItemRegistryValue>(transaction, "Set additional registry value",
                    location.RegistryPath + " [" + name + "]", () => {
                        location.Store.Set(location.Path, name, data, kind);
                        return Read(location, transaction).GetRegistryValue(name);
                    });
            });
        }

        /// <summary>Prepares removing an existing additional registry value from an item.</summary>
        public PendingMenuChange<object> PrepareRemoveRegistryValue(
            MenuTarget target,
            MenuScope scope,
            string keyPath,
            string name,
            MenuItemType? expectedType = null) {
            return Prepare(transaction => {
                MenuLocation location = ResolveExisting(target, scope, keyPath, transaction);
                RegistryMenuItemShape shape = RequiredShape(location, expectedType, transaction);
                shape.Item.GetRegistryValue(name);
                return new PendingMenuChange<object>(transaction, "Remove additional registry value",
                    location.RegistryPath + " [" + name + "]", () => {
                        location.Store.Clear(location.Path, name);
                        return null;
                    });
            });
        }

        PendingMenuChange<ContextMenuItem> PrepareTransfer(
            bool move,
            MenuTarget target,
            MenuScope scope,
            string keyPath,
            string destinationKeyPath,
            MenuTarget? destinationTarget,
            MenuScope? destinationScope,
            MenuItemType? expectedType) {
            return Prepare(transaction => {
                MenuLocation source = ResolveExisting(target, scope, keyPath, transaction);
                RegistryMenuItemShape shape = RequiredShape(source, expectedType, transaction);
                MenuTree tree = BuildTree(source, shape, transaction);
                MenuScope toScope = destinationScope ?? source.Scope;
                if (toScope == MenuScope.Effective) throw new ArgumentException("Choose a physical registry scope for a mutation.", "destinationScope");
                MenuLocation destination = roots.Locate(destinationTarget ?? source.Target, toScope,
                    MenuKeyPath.Normalize(destinationKeyPath), transaction);
                if (destination.RegistryPath.StartsWith(source.RegistryPath + "\\", StringComparison.OrdinalIgnoreCase)) {
                    throw new InvalidOperationException("Destination is inside the source.");
                }
                if (destination.Store.Read(destination.Path) != null) throw new IOException("Destination already exists: " + destination.RegistryPath);
                if (destination.KeyPath.IndexOf('\\') >= 0 &&
                    (shape.Node.Values.ContainsKey("Extended") || shape.Node.Values.ContainsKey("Position"))) {
                    throw new InvalidOperationException("Clear root-only properties before transferring this item into a group.");
                }
                AssertParent(destination, transaction);
                string action = (move ? "Move" : "Copy") + " menu item";
                return new PendingMenuChange<ContextMenuItem>(transaction, action, source.RegistryPath + " -> " + destination.RegistryPath, () => {
                    CopyTree(tree, destination, transaction);
                    AssertTreeSnapshot(tree, destination);
                    if (move) {
                        AssertTreeSnapshot(tree, source);
                        RemoveTree(tree);
                    }
                    return Read(destination, transaction);
                });
            });
        }

        static PendingMenuChange<T> Prepare<T>(Func<RegistryTransaction, PendingMenuChange<T>> validate) {
            RegistryTransaction transaction = new RegistryTransaction();
            try {
                return validate(transaction);
            }
            catch {
                transaction.Dispose();
                throw;
            }
        }

        MenuLocation ResolveExisting(MenuTarget target, MenuScope scope, string keyPath, RegistryTransaction transaction) {
            string logicalPath = MenuKeyPath.Normalize(keyPath);
            if (scope == MenuScope.Effective) {
                MenuLocation machine = roots.Locate(target, MenuScope.LocalMachine, logicalPath, transaction);
                if (machine.Store.Read(machine.Path) != null) {
                    throw new InvalidOperationException("Select a physical scope to change '" + logicalPath + "' from the effective view.");
                }
                scope = MenuScope.CurrentUser;
            }
            return roots.Locate(target, scope, logicalPath, transaction);
        }

        RegistryMenuItemShape RequiredShape(MenuLocation location, MenuItemType? expectedType, RegistryTransaction transaction) {
            RegistryMenuItemShape shape = MenuItemInspector.Find(roots, location.Target, location.Scope, location.KeyPath, transaction);
            if (shape == null) throw new KeyNotFoundException("No supported menu item at '" + location.RegistryPath + "'.");
            if (expectedType.HasValue && shape.ItemType != expectedType.Value) {
                throw new InvalidOperationException("The item type at '" + location.RegistryPath + "' has changed. Read the item again.");
            }
            return shape;
        }

        void AssertParent(MenuLocation location, RegistryTransaction transaction) {
            string parent = MenuKeyPath.GetParent(location.KeyPath);
            if (parent.Length == 0) return;
            MenuLocation parentLocation = roots.Locate(location.Target, location.Scope, parent, transaction);
            if (RequiredShape(parentLocation, null, transaction).ItemType != MenuItemType.Group) {
                throw new InvalidOperationException("Parent '" + parent + "' must be a supported group.");
            }
        }

        ContextMenuItem Read(MenuLocation location, RegistryTransaction transaction) {
            return new ContextMenuReader(roots, transaction).GetItem(location.Target, location.KeyPath, location.Scope);
        }

        sealed class ValueChange {
            internal string Path;
            internal string Name;
            internal string Value;
            internal RegistryValueKind Kind;
        }

        static List<ValueChange> FieldChanges(MenuLocation location, MenuItemType type, MenuItemChanges changes, RegistryMenuItemShape existing) {
            bool nested = location.KeyPath.IndexOf('\\') >= 0;
            if (nested && (changes.IsExtendedSet || changes.IsPositionSet)) {
                throw new InvalidOperationException("Extended and Position apply only to root items.");
            }
            if (changes.IsCommandSet && type != MenuItemType.Command) throw new InvalidOperationException("Only command items accept command text.");
            if (changes.IsSelectionModeSet && type != MenuItemType.Command) throw new InvalidOperationException("SelectionMode applies only to command items.");
            if (changes.IsShowUacShieldSet && type != MenuItemType.Command) throw new InvalidOperationException("ShowUacShield applies only to command items.");

            List<ValueChange> result = new List<ValueChange>();
            Action<string, string, string, string, bool> add = (field, valuePath, name, value, isCommand) => {
                if (value != null && value.IndexOf('\0') >= 0) throw new ArgumentException(field + " contains a null character.");
                RegistryValueKind kind = RegistryValueKind.String;
                if (value != null && existing != null) {
                    RegistryValueData current;
                    Dictionary<string, RegistryValueData> values = isCommand ? existing.Body.Values : existing.Node.Values;
                    if (values.TryGetValue(name, out current)) kind = current.Kind;
                }
                result.Add(new ValueChange { Path = valuePath, Name = name, Value = value, Kind = kind });
            };

            string path = location.Path;
            if (changes.IsNameSet) {
                if (String.IsNullOrWhiteSpace(changes.Name)) throw new ArgumentException("Name must contain text.");
                add("Name", path, type == MenuItemType.Group ? "MUIVerb" : String.Empty, changes.Name, false);
            }
            if (changes.IsCommandSet) {
                if (String.IsNullOrWhiteSpace(changes.Command)) throw new ArgumentException("Command must contain text.");
                add("Command", path + "\\command", String.Empty, changes.Command, true);
            }
            if (changes.IsIconPathSet) {
                add("IconPath", path, "Icon", String.IsNullOrEmpty(changes.IconPath) ? null : changes.IconPath, false);
            }
            if (changes.IsPositionSet) {
                add("Position", path, "Position", changes.Position.HasValue ? changes.Position.Value.ToString() : null, false);
            }
            if (changes.IsExtendedSet) {
                add("Extended", path, "Extended", changes.Extended ? String.Empty : null, false);
            }
            if (changes.IsSelectionModeSet) {
                string model = null;
                if (changes.SelectionMode.HasValue) {
                    switch (changes.SelectionMode.Value) {
                        case MenuSelectionMode.Single: model = "Single"; break;
                        case MenuSelectionMode.Batch: model = "Player"; break;
                        case MenuSelectionMode.PerItem: model = "Document"; break;
                        default: throw new ArgumentOutOfRangeException("changes", "Unknown selection mode.");
                    }
                }
                add("SelectionMode", path, "MultiSelectModel", model, false);
            }
            if (changes.IsAppliesToSet) {
                add("AppliesTo", path, "AppliesTo", changes.AppliesTo == null ? null : changes.AppliesTo.ToAqs(), false);
            }
            if (changes.IsShowUacShieldSet) {
                add("ShowUacShield", path, "HasLUAShield", changes.ShowUacShield ? String.Empty : null, false);
            }
            return result;
        }

        static void Write(RegistryStore store, IEnumerable<ValueChange> changes) {
            foreach (ValueChange change in changes) {
                if (change.Value == null) store.Clear(change.Path, change.Name);
                else store.Set(change.Path, change.Name, change.Value, change.Kind);
            }
        }

        sealed class MenuTree {
            internal MenuLocation Location;
            internal RegistryMenuItemShape Shape;
            internal List<MenuTree> Children = new List<MenuTree>();
        }

        MenuTree BuildTree(MenuLocation location, RegistryMenuItemShape shape, RegistryTransaction transaction) {
            MenuTree tree = new MenuTree { Location = location, Shape = shape };
            if (shape.ItemType != MenuItemType.Group) return tree;
            foreach (string key in shape.Body.Children) {
                MenuLocation child = roots.Locate(location.Target, location.Scope, MenuKeyPath.Join(location.KeyPath, key), transaction);
                RegistryMenuItemShape childShape = MenuItemInspector.TryRead(child);
                if (childShape == null) throw new InvalidOperationException("Unsupported child at '" + child.RegistryPath + "'. The operation was cancelled.");
                tree.Children.Add(BuildTree(child, childShape, transaction));
            }
            return tree;
        }

        void CopyTree(MenuTree tree, MenuLocation destination, RegistryTransaction transaction) {
            RegistryStore store = destination.Store;
            store.Create(destination.Path, true);
            foreach (KeyValuePair<string, RegistryValueData> entry in tree.Shape.Node.Values) {
                store.Set(destination.Path, entry.Key, entry.Value.Data, entry.Value.Kind);
            }
            string body = destination.Path + "\\" + tree.Shape.BodyName;
            store.Create(body, true);
            foreach (KeyValuePair<string, RegistryValueData> entry in tree.Shape.Body.Values) {
                store.Set(body, entry.Key, entry.Value.Data, entry.Value.Kind);
            }
            foreach (MenuTree child in tree.Children) {
                string key = MenuKeyPath.GetLeaf(child.Location.KeyPath);
                CopyTree(child, roots.Locate(destination.Target, destination.Scope, MenuKeyPath.Join(destination.KeyPath, key), transaction), transaction);
            }
        }

        static void RemoveTree(MenuTree tree) {
            foreach (MenuTree child in tree.Children) RemoveTree(child);
            MenuLocation location = tree.Location;
            location.Store.DeleteLeaf(location.Path + "\\" + tree.Shape.BodyName);
            location.Store.DeleteLeaf(location.Path);
        }

        /// <summary>Checks that a location holds exactly the keys and values captured in the tree.</summary>
        static void AssertTreeSnapshot(MenuTree tree, MenuLocation location) {
            AssertTreeSnapshot(tree, location.Store, location.Path);
        }

        static void AssertTreeSnapshot(MenuTree tree, RegistryStore store, string path) {
            AssertKey(store, path, tree.Shape.Node);
            AssertKey(store, path + "\\" + tree.Shape.BodyName, tree.Shape.Body);
            foreach (MenuTree child in tree.Children) {
                AssertTreeSnapshot(child, store, path + "\\shell\\" + MenuKeyPath.GetLeaf(child.Location.KeyPath));
            }
        }

        static void AssertKey(RegistryStore store, string path, RegistryKeyData expected) {
            RegistryKeyData actual = store.Read(path);
            if (actual == null || actual.Values.Count != expected.Values.Count || actual.Children.Length != expected.Children.Length) {
                throw new IOException("Menu tree verification failed at '" + path + "'.");
            }
            foreach (KeyValuePair<string, RegistryValueData> entry in expected.Values) {
                RegistryValueData copied;
                if (!actual.Values.TryGetValue(entry.Key, out copied) || copied.Kind != entry.Value.Kind ||
                    !MenuRegistryValues.DataEquals(copied.Data, entry.Value.Data)) {
                    throw new IOException("Menu tree verification failed for '" + entry.Key + "' at '" + path + "'.");
                }
            }
        }
    }
}
