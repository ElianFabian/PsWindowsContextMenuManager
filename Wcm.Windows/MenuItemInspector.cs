using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.Win32;

namespace Wcm.Windows {
    /// <summary>A key that passed the supported-layout checks, with the raw data mutations need.</summary>
    internal sealed class RegistryMenuItemShape {
        internal MenuItemType ItemType;
        internal RegistryKeyData Node;
        internal RegistryKeyData Body;
        internal string BodyName;
        internal ContextMenuItem Item;

        internal ContextMenuItem WithChildCount(int childCount) {
            ContextMenuItem source = Item;
            return new ContextMenuItem(source.Target, source.Scope, source.KeyPath, source.RegistryPath, source.Type,
                source.Name, source.IconPath, source.Position, source.AppliesTo, source.IsExtended, source.ShowUacShield,
                source.SelectionMode, source.Command, childCount, source.AdditionalValues);
        }
    }

    /// <summary>Classifies registry layouts supported by the library.</summary>
    internal static class MenuItemInspector {
        static readonly HashSet<RegistryValueKind> AdditionalKinds = new HashSet<RegistryValueKind>(MenuRegistryValues.SupportedKinds);

        /// <summary>Classifies one key, or returns null when it is missing or not a supported layout.</summary>
        internal static RegistryMenuItemShape TryRead(MenuLocation location) {
            RegistryStore store = location.Store;
            string keyPath = location.KeyPath;
            RegistryKeyData node = store.Read(location.Path);
            if (node == null || node.Children.Length != 1) return null;
            string structure = node.Children[0];
            MenuItemType type;
            string label;
            HashSet<string> allowed = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "Icon", "AppliesTo" };
            if (keyPath.IndexOf('\\') < 0) {
                allowed.Add("Extended");
                allowed.Add("Position");
            }
            if (String.Equals(structure, "command", StringComparison.OrdinalIgnoreCase)) {
                type = MenuItemType.Command;
                label = String.Empty;
                allowed.Add(String.Empty);
                allowed.Add("MultiSelectModel");
                allowed.Add("HasLUAShield");
            }
            else if (String.Equals(structure, "shell", StringComparison.OrdinalIgnoreCase)) {
                type = MenuItemType.Group;
                label = "MUIVerb";
                allowed.Add("MUIVerb");
                allowed.Add("SubCommands");
            }
            else return null;

            Dictionary<string, RegistryValueData> additional = new Dictionary<string, RegistryValueData>(StringComparer.OrdinalIgnoreCase);
            foreach (KeyValuePair<string, RegistryValueData> entry in node.Values) {
                if (MenuRegistryValues.Reserved.Contains(entry.Key)) {
                    if (!allowed.Contains(entry.Key) || !IsStringKind(entry.Value.Kind)) return null;
                }
                else if (!AdditionalKinds.Contains(entry.Value.Kind)) {
                    return null;
                }
                else {
                    additional.Add(entry.Key, entry.Value);
                }
            }

            RegistryValueData value;
            if (node.Values.TryGetValue("AppliesTo", out value) && value.Kind != RegistryValueKind.String) return null;
            if (node.Values.TryGetValue("HasLUAShield", out value) && !IsEmptyString(value)) return null;
            if (!node.Values.TryGetValue(label, out value) || String.IsNullOrWhiteSpace(Text(value))) return null;
            string name = Text(value);
            if (node.Values.TryGetValue("Position", out value) && !IsOneOf(Text(value), "Top", "Bottom")) return null;
            if (node.Values.TryGetValue("Extended", out value) && !IsEmptyString(value)) return null;

            MenuSelectionMode? selectionMode = null;
            if (node.Values.TryGetValue("MultiSelectModel", out value)) {
                if (value.Kind != RegistryValueKind.String) return null;
                string model = Text(value);
                if (IsOneOf(model, "Single")) selectionMode = MenuSelectionMode.Single;
                else if (IsOneOf(model, "Player")) selectionMode = MenuSelectionMode.Batch;
                else if (IsOneOf(model, "Document")) selectionMode = MenuSelectionMode.PerItem;
                else return null;
            }

            RegistryKeyData body = store.Read(location.Path + "\\" + structure);
            if (body == null) return null;
            string command = null;
            if (type == MenuItemType.Command) {
                if (body.Children.Length != 0 || body.Values.Count != 1 || !body.Values.TryGetValue(String.Empty, out value)) return null;
                if (!IsStringKind(value.Kind) || String.IsNullOrWhiteSpace(Text(value))) return null;
                command = Text(value);
            }
            else if (!node.Values.TryGetValue("SubCommands", out value) || !IsEmptyString(value) || body.Values.Count != 0) {
                return null;
            }

            string iconPath = node.Values.TryGetValue("Icon", out value) ? Text(value) : null;
            string position = node.Values.TryGetValue("Position", out value) ? Text(value) : null;
            string appliesTo = node.Values.TryGetValue("AppliesTo", out value) ? Text(value) : null;
            ContextMenuItem item = new ContextMenuItem(location.Target, location.Scope, keyPath, location.RegistryPath, type, name,
                iconPath, position, appliesTo, node.Values.ContainsKey("Extended"),
                node.Values.ContainsKey("HasLUAShield"), selectionMode, command, 0, additional);
            return new RegistryMenuItemShape { ItemType = type, Node = node, Body = body, BodyName = structure, Item = item };
        }

        /// <summary>
        /// Classifies every key along a logical path. Every ancestor must be a supported group;
        /// returns null otherwise.
        /// </summary>
        internal static RegistryMenuItemShape Find(MenuRoots roots, MenuTarget target, MenuScope scope, string keyPath,
            RegistryTransaction transaction) {
            string current = String.Empty;
            RegistryMenuItemShape shape = null;
            foreach (string part in keyPath.Split('\\')) {
                current = current.Length == 0 ? part : current + "\\" + part;
                shape = TryRead(roots.Locate(target, scope, current, transaction));
                if (shape == null || (current != keyPath && shape.ItemType != MenuItemType.Group)) return null;
            }
            return shape;
        }

        /// <summary>The supported direct children of a group body, in registry order.</summary>
        internal static IEnumerable<RegistryMenuItemShape> Children(MenuRoots roots, MenuTarget target, MenuScope scope,
            string parentKeyPath, RegistryKeyData body, RegistryTransaction transaction) {
            foreach (string child in body.Children) {
                if (!MenuKeyPath.IsValidChildName(child)) continue;
                string keyPath = String.IsNullOrEmpty(parentKeyPath) ? child : parentKeyPath + "\\" + child;
                RegistryMenuItemShape shape = TryRead(roots.Locate(target, scope, keyPath, transaction));
                if (shape != null) yield return shape;
            }
        }

        /// <summary>The public snapshot of a shape, with its supported child count.</summary>
        internal static ContextMenuItem ToItem(MenuRoots roots, RegistryMenuItemShape shape, RegistryTransaction transaction) {
            if (shape.ItemType != MenuItemType.Group) return shape.Item;
            ContextMenuItem item = shape.Item;
            return shape.WithChildCount(Children(roots, item.Target, item.Scope, item.KeyPath, shape.Body, transaction).Count());
        }

        static string Text(RegistryValueData value) {
            return Convert.ToString(value.Data);
        }

        static bool IsEmptyString(RegistryValueData value) {
            return value.Kind == RegistryValueKind.String && String.IsNullOrEmpty(Text(value));
        }

        // The Shell compares these values case-insensitively.
        static bool IsOneOf(string value, params string[] candidates) {
            return candidates.Any(candidate => String.Equals(value, candidate, StringComparison.OrdinalIgnoreCase));
        }

        static bool IsStringKind(RegistryValueKind kind) {
            return kind == RegistryValueKind.String || kind == RegistryValueKind.ExpandString;
        }
    }
}
