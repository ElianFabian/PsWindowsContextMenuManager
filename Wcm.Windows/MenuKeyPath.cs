using System;
using System.Linq;

namespace Wcm.Windows {
    /// <summary>
    /// Logical menu item paths: literal key names separated by <c>\</c> (or <c>/</c>), such as
    /// <c>Tools\Inspect</c>. Each segment is one registry key below a <c>shell</c> key.
    /// </summary>
    public static class MenuKeyPath {
        /// <summary>The longest registry key name Windows accepts.</summary>
        public const int MaxSegmentLength = 255;

        /// <summary>
        /// Validates a path and returns it with backslash separators. Throws <see cref="ArgumentException"/>
        /// for an empty segment, <c>.</c>, <c>..</c>, a control character or a segment over 255 characters.
        /// </summary>
        public static string Normalize(string keyPath) {
            string normalized = (keyPath ?? String.Empty).Replace('/', '\\');
            foreach (string segment in normalized.Split('\\')) {
                if (!IsValidSegment(segment)) {
                    throw new ArgumentException("Invalid literal menu path '" + keyPath +
                        "'. Use nonempty key segments separated by a slash.", "keyPath");
                }
            }
            return normalized;
        }

        /// <summary>
        /// Appends one key name to a parent path (empty or null for a root item) and returns the
        /// normalized result.
        /// </summary>
        public static string Join(string parentKeyPath, string key) {
            if (String.IsNullOrEmpty(key) || key.IndexOf('\\') >= 0 || key.IndexOf('/') >= 0) {
                throw new ArgumentException("Expected a single key segment: '" + key + "'.", "key");
            }
            string segment = Normalize(key);
            return String.IsNullOrEmpty(parentKeyPath) ? segment : Normalize(parentKeyPath) + "\\" + segment;
        }

        /// <summary>
        /// Returns the parent path, or an empty string for a root item. It only splits the text;
        /// call <see cref="Normalize"/> first to validate a path.
        /// </summary>
        public static string GetParent(string keyPath) {
            string path = (keyPath ?? String.Empty).Replace('/', '\\');
            int index = path.LastIndexOf('\\');
            return index < 0 ? String.Empty : path.Substring(0, index);
        }

        /// <summary>
        /// Returns the last key name. It only splits the text; call <see cref="Normalize"/> first to
        /// validate a path.
        /// </summary>
        public static string GetLeaf(string keyPath) {
            string path = (keyPath ?? String.Empty).Replace('/', '\\');
            return path.Substring(path.LastIndexOf('\\') + 1);
        }

        internal static bool IsValidSegment(string segment) {
            return !String.IsNullOrWhiteSpace(segment) && segment != "." && segment != ".." &&
                segment.Length <= MaxSegmentLength && !segment.Any(character => character < 0x20);
        }

        /// <summary>Whether a registry subkey name can be addressed as one path segment.</summary>
        internal static bool IsValidChildName(string child) {
            return IsValidSegment(child) && child.IndexOf('/') < 0 && child.IndexOf('\\') < 0;
        }
    }
}
