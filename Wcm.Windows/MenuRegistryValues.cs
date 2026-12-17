using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.Win32;

namespace Wcm.Windows {
    /// <summary>Rules for the additional registry values stored on a menu item's key.</summary>
    public static class MenuRegistryValues {
        /// <summary>
        /// Value names that are managed by item properties or that belong to layouts the library does
        /// not manage. They cannot be read or changed as additional values.
        /// </summary>
        public static IEnumerable<string> ReservedNames { get { return Reserved.ToArray(); } }

        /// <summary>The value kinds supported for additional values.</summary>
        public static IEnumerable<RegistryValueKind> SupportedKinds { get { return Kinds.ToArray(); } }

        internal static readonly HashSet<string> Reserved = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
            "", "Icon", "AppliesTo", "Extended", "Position", "MUIVerb", "SubCommands",
            "MultiSelectModel", "HasLUAShield", "DelegateExecute", "ExplorerCommandHandler",
            "ExtendedSubCommandsKey", "ProgrammaticAccessOnly", "LegacyDisable"
        };

        static readonly RegistryValueKind[] Kinds = {
            RegistryValueKind.String, RegistryValueKind.ExpandString, RegistryValueKind.DWord,
            RegistryValueKind.QWord, RegistryValueKind.MultiString, RegistryValueKind.Binary
        };

        /// <summary>Throws <see cref="ArgumentException"/> when a name cannot be used for an additional value.</summary>
        public static void ValidateAdditionalName(string name) {
            if (String.IsNullOrEmpty(name)) {
                throw new ArgumentException("An additional registry value requires a nonempty name.", "name");
            }
            if (name.Length > 16383 || name.IndexOf('\0') >= 0) {
                throw new ArgumentException("The registry value name is invalid or too long.", "name");
            }
            if (Reserved.Contains(name)) {
                throw new ArgumentException("Registry value '" + name +
                    "' is managed by the item API or belongs to an unsupported item structure.", "name");
            }
        }

        /// <summary>
        /// Converts caller data to the form stored for a kind: a string for String and ExpandString,
        /// a 32-bit integer for DWord (<see cref="int"/>, <see cref="uint"/> or an in-range <see cref="long"/>),
        /// a 64-bit integer for QWord, a <see cref="T:string[]"/> for MultiString and a <see cref="T:byte[]"/>
        /// for Binary. Throws <see cref="ArgumentException"/> for other data.
        /// </summary>
        public static object ToRegistryData(RegistryValueKind kind, object value) {
            switch (kind) {
                case RegistryValueKind.String:
                case RegistryValueKind.ExpandString: {
                    string text = value as string;
                    if (text == null) throw new ArgumentException(kind + " values require a string.", "value");
                    if (text.IndexOf('\0') >= 0) throw new ArgumentException("Registry string values cannot contain null characters.", "value");
                    return text;
                }
                case RegistryValueKind.DWord:
                    if (value is int) return value;
                    if (value is uint) return unchecked((int)(uint)value);
                    if (value is long) {
                        long number = (long)value;
                        if (number >= Int32.MinValue && number <= UInt32.MaxValue) return unchecked((int)(uint)number);
                    }
                    throw new ArgumentException("DWord values require a 32-bit integer.", "value");
                case RegistryValueKind.QWord:
                    if (value is long) return value;
                    if (value is int) return (long)(int)value;
                    if (value is uint) return (long)(uint)value;
                    if (value is ulong) return unchecked((long)(ulong)value);
                    throw new ArgumentException("QWord values require a 64-bit integer.", "value");
                case RegistryValueKind.MultiString: {
                    string[] entries = value as string[];
                    if (entries == null) throw new ArgumentException("MultiString values require a string array.", "value");
                    if (entries.Any(entry => entry == null || entry.IndexOf('\0') >= 0)) {
                        throw new ArgumentException("MultiString entries cannot be null or contain null characters.", "value");
                    }
                    return (string[])entries.Clone();
                }
                case RegistryValueKind.Binary: {
                    byte[] bytes = value as byte[];
                    if (bytes == null) throw new ArgumentException("Binary values require a byte array.", "value");
                    return (byte[])bytes.Clone();
                }
                default:
                    throw new ArgumentException("Unsupported registry value kind '" + kind + "'.", "kind");
            }
        }

        /// <summary>Returns stored data in its natural unsigned form for DWord and QWord values.</summary>
        public static object FromRegistryData(RegistryValueData data) {
            if (data == null) throw new ArgumentNullException("data");
            if (data.Kind == RegistryValueKind.DWord && data.Data is int) return unchecked((uint)(int)data.Data);
            if (data.Kind == RegistryValueKind.QWord && data.Data is long) return unchecked((ulong)(long)data.Data);
            string[] strings = data.Data as string[];
            if (strings != null) return (string[])strings.Clone();
            byte[] bytes = data.Data as byte[];
            if (bytes != null) return (byte[])bytes.Clone();
            return data.Data;
        }

        /// <summary>Compares stored payloads by content, including arrays.</summary>
        internal static bool DataEquals(object left, object right) {
            byte[] leftBytes = left as byte[], rightBytes = right as byte[];
            if (leftBytes != null && rightBytes != null) return leftBytes.SequenceEqual(rightBytes);
            string[] leftStrings = left as string[], rightStrings = right as string[];
            if (leftStrings != null && rightStrings != null) return leftStrings.SequenceEqual(rightStrings, StringComparer.Ordinal);
            return Equals(left, right);
        }
    }
}
