using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Globalization;
using System.Linq;

namespace Wcm.Windows {
    /// <summary>Shell properties supported in <c>AppliesTo</c> conditions.</summary>
    public enum MenuConditionProperty {
        /// <summary><c>System.FileExtension</c> (text).</summary>
        FileExtension,
        /// <summary><c>System.FileName</c> (text).</summary>
        FileName,
        /// <summary><c>System.ItemName</c> (text).</summary>
        ItemName,
        /// <summary><c>System.Size</c> in bytes (integer).</summary>
        Size,
        /// <summary><c>System.DateCreated</c> (date).</summary>
        DateCreated,
        /// <summary><c>System.DateModified</c> (date).</summary>
        DateModified
    }

    /// <summary>Comparisons supported in <c>AppliesTo</c> conditions.</summary>
    public enum MenuConditionOperator {
        Equal,
        NotEqual,
        GreaterThan,
        GreaterThanOrEqual,
        LessThan,
        LessThanOrEqual,
        /// <summary>Text prefix (text properties only).</summary>
        StartsWith,
        /// <summary>Text suffix (text properties only).</summary>
        EndsWith,
        /// <summary>Text sequence (text properties only).</summary>
        Contains
    }

    /// <summary>How a condition group combines its children.</summary>
    public enum MenuConditionGroupOperator {
        /// <summary>All children must match (AND).</summary>
        AllOf,
        /// <summary>Any child must match (OR).</summary>
        AnyOf
    }

    /// <summary>
    /// A typed Shell <c>AppliesTo</c> condition. It is validated when created and compiles to
    /// Advanced Query Syntax (AQS) with <see cref="ToAqs"/>.
    /// </summary>
    public abstract class MenuCondition {
        internal MenuCondition() {
        }

        /// <summary><c>Property</c> for a comparison, <c>Group</c> for AllOf/AnyOf.</summary>
        public abstract string Kind { get; }

        /// <summary>The AQS text stored in the item's <c>AppliesTo</c> value.</summary>
        public abstract string ToAqs();

        public override string ToString() {
            return ToAqs();
        }

        /// <summary>
        /// Compares a property with a value: a string for text properties, an integer for
        /// <see cref="MenuConditionProperty.Size"/>, and a <see cref="DateTime"/> or
        /// <see cref="DateTimeOffset"/> for date properties. Throws <see cref="ArgumentException"/>
        /// for an invalid combination.
        /// </summary>
        public static MenuCondition Compare(MenuConditionProperty property, MenuConditionOperator op, object value) {
            return new MenuPropertyCondition(property, op, value);
        }

        /// <summary>Combines one or more conditions with AND.</summary>
        public static MenuCondition AllOf(params MenuCondition[] conditions) {
            return new MenuConditionGroup(MenuConditionGroupOperator.AllOf, conditions);
        }

        /// <summary>Combines one or more conditions with OR.</summary>
        public static MenuCondition AnyOf(params MenuCondition[] conditions) {
            return new MenuConditionGroup(MenuConditionGroupOperator.AnyOf, conditions);
        }
    }

    /// <summary>A comparison of one Shell property with a value.</summary>
    public sealed class MenuPropertyCondition : MenuCondition {
        static readonly Dictionary<MenuConditionProperty, string> PropertyNames = new Dictionary<MenuConditionProperty, string> {
            { MenuConditionProperty.FileExtension, "System.FileExtension" },
            { MenuConditionProperty.FileName, "System.FileName" },
            { MenuConditionProperty.ItemName, "System.ItemName" },
            { MenuConditionProperty.Size, "System.Size" },
            { MenuConditionProperty.DateCreated, "System.DateCreated" },
            { MenuConditionProperty.DateModified, "System.DateModified" }
        };

        static readonly Dictionary<MenuConditionOperator, string> OperatorTokens = new Dictionary<MenuConditionOperator, string> {
            { MenuConditionOperator.Equal, "=" },
            { MenuConditionOperator.NotEqual, "<>" },
            { MenuConditionOperator.GreaterThan, ">" },
            { MenuConditionOperator.GreaterThanOrEqual, ">=" },
            { MenuConditionOperator.LessThan, "<" },
            { MenuConditionOperator.LessThanOrEqual, "<=" },
            { MenuConditionOperator.StartsWith, "~<" },
            { MenuConditionOperator.EndsWith, "~>" },
            { MenuConditionOperator.Contains, "~=" }
        };

        static readonly Type[] IntegerTypes = {
            typeof(sbyte), typeof(byte), typeof(short), typeof(ushort),
            typeof(int), typeof(uint), typeof(long), typeof(ulong)
        };

        readonly string aqs;

        public MenuConditionProperty Property { get; private set; }
        public MenuConditionOperator Operator { get; private set; }
        public object Value { get; private set; }

        public override string Kind { get { return "Property"; } }

        public MenuPropertyCondition(MenuConditionProperty property, MenuConditionOperator op, object value) {
            if (!PropertyNames.ContainsKey(property)) throw new ArgumentOutOfRangeException("property");
            if (!OperatorTokens.ContainsKey(op)) throw new ArgumentOutOfRangeException("op");
            if (value == null) throw new ArgumentNullException("value");
            Property = property;
            Operator = op;
            Value = value;
            aqs = PropertyNames[property] + ":" + OperatorTokens[op] + FormatValue(property, op, value);
        }

        public override string ToAqs() {
            return aqs;
        }

        static string FormatValue(MenuConditionProperty property, MenuConditionOperator op, object value) {
            bool comparison = op <= MenuConditionOperator.LessThanOrEqual;
            switch (property) {
                case MenuConditionProperty.Size:
                    if (!IntegerTypes.Contains(value.GetType()) || !comparison) {
                        throw new ArgumentException("Size conditions require an integer value and a numeric comparison operator.", "value");
                    }
                    return Convert.ToString(value, CultureInfo.InvariantCulture);
                case MenuConditionProperty.DateCreated:
                case MenuConditionProperty.DateModified:
                    if (!comparison) throw new ArgumentException("Date conditions require a date comparison operator.", "op");
                    if (value is DateTime) {
                        return ((DateTime)value).ToString("yyyy-MM-ddTHH:mm:ssK", CultureInfo.InvariantCulture);
                    }
                    if (value is DateTimeOffset) {
                        return ((DateTimeOffset)value).ToString("yyyy-MM-ddTHH:mm:sszzz", CultureInfo.InvariantCulture);
                    }
                    throw new ArgumentException("DateCreated and DateModified conditions require a DateTime or DateTimeOffset value.", "value");
                default:
                    string text = value as string;
                    if (text == null) {
                        throw new ArgumentException("FileExtension, FileName, and ItemName conditions require a string value.", "value");
                    }
                    if (text.IndexOf('\0') >= 0) throw new ArgumentException("AQS string values cannot contain null characters.", "value");
                    return "\"" + text.Replace("\"", "\"\"") + "\"";
            }
        }
    }

    /// <summary>Conditions combined with AND or OR.</summary>
    public sealed class MenuConditionGroup : MenuCondition {
        public MenuConditionGroupOperator Operator { get; private set; }
        public ReadOnlyCollection<MenuCondition> Children { get; private set; }

        public override string Kind { get { return "Group"; } }

        public MenuConditionGroup(MenuConditionGroupOperator op, IEnumerable<MenuCondition> children) {
            if (op != MenuConditionGroupOperator.AllOf && op != MenuConditionGroupOperator.AnyOf) throw new ArgumentOutOfRangeException("op");
            List<MenuCondition> list = children == null ? new List<MenuCondition>() : children.ToList();
            if (list.Count == 0 || list.Any(child => child == null)) {
                throw new ArgumentException("A condition group requires one or more conditions.", "children");
            }
            Operator = op;
            Children = list.AsReadOnly();
        }

        public override string ToAqs() {
            string joiner = Operator == MenuConditionGroupOperator.AllOf ? " AND " : " OR ";
            return "(" + String.Join(joiner, Children.Select(child => child.ToAqs())) + ")";
        }
    }
}
