# PSWindowsContextMenuManager 0.2.0

Released: 2026-12-11

Version 0.2.0 adds typed Shell `AppliesTo` conditions, selection behavior, and a visual UAC shield option to the Windows Explorer context-menu module.

## Highlights

- Build `AppliesTo` filters with `New-WcmCondition`. Supported comparisons cover file extensions, names, size, and dates. Combine and nest conditions with `-AllOf` and `-AnyOf`.
- Choose `SelectionMode Single`, `Batch`, or `PerItem` for command items. These map to Shell `MultiSelectModel` values `Single`, `Player`, and `Document`.
- Set `ShowUacShield` to display the Shell's UAC shield indicator on a command.
- Prevent creation of canonical Shell verbs and structural registry names as custom item keys.
- Read `SelectionMode`, `AppliesTo`, and `ShowUacShield` from supported item snapshots.
- Follow the new [Usage Guide](USAGE-GUIDE.md) for all public functions and practical DSL examples. See also the [Windows Shell references](CONTEXT-MENU-REFERENCES.md) and [Linux/macOS platform research](PLATFORM-CONTEXT-MENU-RESEARCH.md).

## Compatibility and behavior

- The existing public command family and parameter contract remain available.
- New items cannot use reserved Shell keys such as `open`, `edit`, `print`, `command`, or `shellex`. Use a distinct custom key, for example `OpenInEditor`.
- `ShowUacShield` is a display hint. It does not elevate a process or request administrator privileges.
- `SelectionMode` controls Shell activation behavior; it does not make a script accept multiple paths.
- `AppliesTo` accepts condition objects created by `New-WcmCondition`, not raw AQS strings.

## Validation

The packaged integration suite passed locally with Pester 5.7.1: 21 tests in Windows PowerShell 5.1 and 21 tests in PowerShell 7. The tests use isolated temporary registry keys under HKCU. Explorer's visual rendering of the filter and shield should be checked on the target Windows build.
