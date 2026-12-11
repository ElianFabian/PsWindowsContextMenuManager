# Windows Context Menu Feature References

This document records the Windows Shell documentation used to define the library's supported registry format and to identify possible API additions. The library manages static, command-line verbs and local static cascading groups under the `Software\Classes` registrations for `File`, `Directory`, `Desktop`, and `Drive`. It does not manage COM handlers, app package declarations, file associations, or arbitrary shell registrations.

## Features represented by the public API

| Shell feature | Library representation | Notes |
| --- | --- | --- |
| Static verb label and command | `Name`, `Command` | Command text is preserved literally; callers provide Shell placeholders and quoting. |
| Static cascading menu | `Type = Group` and child items | The module's groups use a local `shell` tree; `SubCommands`/CommandStore cascades are a different format. |
| Extended verb | `Extended` / `IsExtended` | Shell only displays the verb from the Shift context menu. |
| Icon | `IconPath` | Stored as the verb's `Icon` value. |
| Menu position | `Position` (`Top`, `Bottom`) | Applies to root verbs in this supported static format. |
| Selection behavior | `SelectionMode` (`Single`, `Batch`, `PerItem`) | Maps to `MultiSelectModel` values `Single`, `Player`, `Document`. This controls Shell visibility/activation policy, not the script's argument parser. Validate actual argument forwarding in Explorer before advertising batch-script support. |
| Installation scope | `Scope` (`CurrentUser`, `LocalMachine`) | Physical registry hive chosen for the custom verb. |
| User metadata | `Metadata` | Library-owned JSON value; it does not affect Shell behavior. |

## Additional Shell features assessed

| Feature | Potential value | Recommendation |
| --- | --- | --- |
| `AppliesTo` / `DefaultAppliesTo` | Show a verb only when the selected item's Shell properties match an Advanced Query Syntax condition; optionally choose the default verb. | `AppliesTo` has a typed condition DSL with bounded property/operator/value inputs and `AllOf`/`AnyOf` composition. `DefaultAppliesTo` remains unsupported because it changes default-verb selection. |
| `AttributeMask`, `AttributeValue`, `ImpliedSelectionModel` | Gate a static verb using Shell item attributes; the implied selection model distinguishes item verbs from background verbs. | Possible follow-up after the targets and supported attribute flags are specified. The fields are typed DWORDs, unlike string metadata. |
| `HasLUAShield` | Display a UAC shield overlay on the verb. | Exposed as `ShowUacShield` for command items. It is a display hint, not an elevation mechanism; the command must still implement elevation behavior. |
| `Default` value on the parent `shell` key / `NeverDefault` | Influence the default verb for an association or prevent a verb from becoming default. | Defer: risky, association-level, and outside the current model of adding independent custom entries. |
| `CommandFlags`, separators, localized resource strings (`MUIVerb`) | Influence menu layout, flags, separators, or localized labels. | Research case by case. Avoid undocumented numeric flags and resource-string formats until there is a concrete use case and tests. |

## Formats deliberately outside this library

- `ProgrammaticAccessOnly` and `LegacyDisable` change or suppress visibility; the library's classifier should continue excluding such entries unless the format is intentionally supported.
- `DelegateExecute`, `DropTarget`, `ExplorerCommandHandler`, `IContextMenu`, and `IExplorerCommand` use COM or Shell extension activation, not this library's static command-line format.
- `SubCommands` lists verbs in the global `Explorer\CommandStore`; `ExtendedSubCommandsKey` points to a separately registered cascade. Neither is equivalent to a local `shell` group tree, so keep rejecting these formats rather than recursively editing registrations the user did not create through this library.
- File-extension and ProgID associations determine which types receive a verb. This project intentionally exposes the four broad Shell targets rather than managing application file associations.
- Packaged desktop applications can declare File Explorer context menus through package manifest extensions. That is a distinct deployment and ownership model.

## References

- [Creating Shortcut Menu Handlers](https://learn.microsoft.com/en-us/windows/win32/shell/context-menu-handlers) — static verbs, extended verbs, cascades, AQS visibility, `HasLUAShield`, selection models and Shell item attributes.
- [Using Advanced Query Syntax programmatically](https://learn.microsoft.com/en-us/windows/win32/search/-search-3x-advancedquerysyntax) — canonical property names, comparison operators, grouping, and locale considerations for values.
- [How to Employ the Verb Selection Model](https://learn.microsoft.com/en-us/windows/win32/shell/how-to-employ-the-verb-selection-model) — `Single`, `Player`, `Document`, and classic/COM selection limits.
- [Create Cascading Menus with the SubCommands Registry Entry](https://learn.microsoft.com/en-us/windows/win32/shell/how-to--create-cascading-menus-with-the-subcommands-registry-entry) — global CommandStore cascade format.
- [How to Define Extended Verbs](https://learn.microsoft.com/en-us/windows/win32/shell/how-to-define-extended-verbs) — Shift-only verb registration.
- [Extending Shortcut Menus](https://learn.microsoft.com/en-us/windows/win32/shell/context) — static verbs and `%1` command-line substitution.
- [How to Suppress and Control Verb Visibility](https://learn.microsoft.com/en-us/windows/win32/shell/how-to-suppress-and-control-visibility) — policy-based suppression values.
- [Desktop File Explorer context menu extensions](https://learn.microsoft.com/en-us/windows/apps/desktop/modernize/integrate-packaged-app-with-file-explorer) — packaged application registration model.
