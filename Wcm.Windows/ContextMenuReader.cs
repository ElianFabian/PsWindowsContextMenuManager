using System;
using System.Collections.Generic;

namespace Wcm.Windows {
    /// <summary>
    /// Reads supported context-menu items. Changes go through <see cref="ContextMenuEditor"/>.
    /// </summary>
    public sealed class ContextMenuReader {
        readonly MenuRoots roots;
        readonly RegistryTransaction transaction;

        /// <summary>Reads the standard Windows class registrations.</summary>
        public ContextMenuReader() : this(MenuRoots.Standard(), null) {
        }

        /// <summary>
        /// Reads class registrations from the given roots, for example an offline hive
        /// loaded under <c>HKEY_USERS</c> or an isolated test fixture.
        /// </summary>
        public ContextMenuReader(MenuRegistryRoot effective, MenuRegistryRoot currentUser, MenuRegistryRoot localMachine)
            : this(new MenuRoots(effective, currentUser, localMachine), null) {
        }

        /// <summary>
        /// Reads inside an open registry transaction, so a caller sees its own uncommitted changes.
        /// A transaction applies only to physical roots; do not use it for the merged classes view.
        /// </summary>
        public ContextMenuReader(
            MenuRegistryRoot effective,
            MenuRegistryRoot currentUser,
            MenuRegistryRoot localMachine,
            RegistryTransaction transaction)
            : this(new MenuRoots(effective, currentUser, localMachine), transaction) {
        }

        internal ContextMenuReader(MenuRoots roots, RegistryTransaction transaction) {
            this.roots = roots;
            this.transaction = transaction;
        }

        /// <summary>Reads a supported item, or throws <see cref="KeyNotFoundException"/> when there is none.</summary>
        public ContextMenuItem GetItem(MenuTarget target, string keyPath, MenuScope scope = MenuScope.Effective) {
            return GetItem(target, keyPath, scope, null);
        }

        /// <summary>
        /// Reads a supported item. When <paramref name="expectedType"/> is given, also throws
        /// <see cref="InvalidOperationException"/> if the item is now of another type, which
        /// means a caller's earlier snapshot is stale.
        /// </summary>
        public ContextMenuItem GetItem(MenuTarget target, string keyPath, MenuScope scope, MenuItemType? expectedType) {
            ContextMenuItem item = TryGetItem(target, keyPath, scope);
            if (item == null) {
                throw new KeyNotFoundException("No supported menu item at '" +
                    GetRegistryPath(target, scope, keyPath) + "'.");
            }
            if (expectedType.HasValue && item.Type != expectedType.Value) {
                throw new InvalidOperationException("The item type at '" + item.RegistryPath + "' has changed. Read the item again.");
            }
            return item;
        }

        /// <summary>
        /// Reads a supported item, or returns null when the path is missing or uses an unsupported
        /// layout. Invalid paths and registry access errors still throw.
        /// </summary>
        public ContextMenuItem TryGetItem(MenuTarget target, string keyPath, MenuScope scope = MenuScope.Effective) {
            string logicalPath = MenuKeyPath.Normalize(keyPath);
            RegistryMenuItemShape shape = MenuItemInspector.Find(roots, target, scope, logicalPath, transaction);
            return shape == null ? null : MenuItemInspector.ToItem(roots, shape, transaction);
        }

        /// <summary>
        /// Lists supported items below a group, or below the target's class key when
        /// <paramref name="keyPath"/> is null or empty. A <paramref name="maxDepth"/> of 1 returns
        /// direct children only; greater values include that many item levels, each parent before
        /// its descendants. A command path returns that command.
        /// </summary>
        public IList<ContextMenuItem> GetChildItems(
            MenuTarget target,
            string keyPath = null,
            MenuScope scope = MenuScope.Effective,
            int maxDepth = 1) {
            if (maxDepth < 1) throw new ArgumentOutOfRangeException("maxDepth", "The maximum depth must be at least one.");
            List<ContextMenuItem> result = new List<ContextMenuItem>();
            if (String.IsNullOrEmpty(keyPath)) {
                MenuLocation root = roots.Locate(target, scope, String.Empty, transaction);
                RegistryKeyData body = root.Store.Read(root.Path + "\\shell");
                if (body != null) AddChildren(result, target, scope, String.Empty, body, 1, maxDepth);
                return result;
            }
            ContextMenuItem parentItem = GetItem(target, keyPath, scope);
            if (parentItem.Type == MenuItemType.Command) {
                result.Add(parentItem);
                return result;
            }
            RegistryMenuItemShape parent = MenuItemInspector.Find(roots, target, scope, parentItem.KeyPath, transaction);
            if (parent == null) throw new KeyNotFoundException("No supported menu item at '" + parentItem.RegistryPath + "'.");
            AddChildren(result, target, scope, parentItem.KeyPath, parent.Body, 1, maxDepth);
            return result;
        }

        /// <summary>
        /// Returns the registry provider path of an item, or of the target's class key when
        /// <paramref name="keyPath"/> is null or empty. It does not check that the item exists.
        /// </summary>
        public string GetRegistryPath(MenuTarget target, MenuScope scope = MenuScope.Effective, string keyPath = null) {
            string logicalPath = String.IsNullOrEmpty(keyPath) ? String.Empty : MenuKeyPath.Normalize(keyPath);
            return roots.Locate(target, scope, logicalPath, null).RegistryPath;
        }

        void AddChildren(List<ContextMenuItem> result, MenuTarget target, MenuScope scope, string parentKeyPath,
            RegistryKeyData body, int depth, int maxDepth) {
            foreach (RegistryMenuItemShape shape in MenuItemInspector.Children(roots, target, scope, parentKeyPath, body, transaction)) {
                result.Add(MenuItemInspector.ToItem(roots, shape, transaction));
                if (depth < maxDepth && shape.ItemType == MenuItemType.Group) {
                    AddChildren(result, target, scope, shape.Item.KeyPath, shape.Body, depth + 1, maxDepth);
                }
            }
        }
    }
}
