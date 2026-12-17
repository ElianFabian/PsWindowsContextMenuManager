# Changelog

All notable changes to this project are documented here.

## [0.4.0] - 2026-12-17

### Changed

- All menu logic moved into the `Wcm.Windows` .NET library: registry transactions, the supported-layout rules, reads, writes, validation, additional registry values, `AppliesTo` conditions, key paths and opening Registry Editor. The cmdlets are now thin wrappers that keep their parameters, pipeline, `-WhatIf`/`-Confirm` and output objects.
- The release package includes the compiled library for Windows PowerShell 5.1 (`lib/net452`) and PowerShell 7 (`lib/netstandard2.0`). A source checkout without a built library compiles the sources at import.
- Every write is validated completely before `-WhatIf` or `-Confirm`, so a preview reports the same errors as the real command.
- `AppliesTo` conditions are validated when `New-WcmCondition` creates them instead of when they are applied. `New-WcmCondition` returns a `Wcm.Windows.MenuCondition` (still tagged `Wcm.MenuCondition`).

### Removed

- **Breaking:** the metadata feature. `New-WcmItem` no longer accepts `-Metadata`; `Set-WcmItemProperty` no longer accepts `-Metadata` or `-RemoveMetadataKey`; `Wcm.MenuItem` no longer has a `Metadata` property. Use additional registry values (`*-WcmItemRegistryValue`) to store data on an item.
- Existing `PSWindowsContextMenuManager.Metadata` values are no longer reserved. They are reported by `Get-WcmItemRegistryValue`, kept on copy and move, and can be removed with `Remove-WcmItemRegistryValue`. Malformed JSON in that value no longer blocks operations on the item.

### Added

- A read-only .NET API in `Wcm.Windows`: `ContextMenuReader.GetItem` and `ContextMenuReader.GetChildItems` (and `TryGetItem`) return read-only `ContextMenuItem` snapshots for the `File`, `Directory`, `Desktop` and `Drive` targets in any scope. A `MenuRegistryRoot` per scope can point the reader at other class registrations, such as an offline hive.
- A .NET write API: `ContextMenuEditor` prepares creations, updates, copies, moves, removals and additional registry value changes as `PendingMenuChange` objects that are written only on `Commit()`. `MenuItemChanges` lists the properties to change; `MenuCondition`, `MenuKeyPath`, `MenuRegistryValues` and `RegistryEditorLauncher` expose the condition, path, value and Registry Editor rules.
- Integration tests for the .NET API in `tests/ContextMenuReader.Tests.ps1` and `tests/ContextMenuEditor.Tests.ps1`, which now hold the tests for menu rules. `tests/Menu.Tests.ps1` keeps only the tests for the PowerShell layer. The test runner now runs every `*.Tests.ps1` file.

## [0.3.0] - 2026-12-16

### Added

- `Get-WcmItemRegistryValue`, `Set-WcmItemRegistryValue`, and `Remove-WcmItemRegistryValue` for additional typed registry values on supported context-menu items.
- Support for `String`, `ExpandString`, `DWord`, `QWord`, `MultiString`, and `Binary` registry value kinds, preserving them across item copies and moves.

### Compatibility

- The new registry value commands operate only on additional values of supported menu items. Existing item properties such as `Name`, `IconPath`, `AppliesTo`, and `SelectionMode` remain managed by the item API.
- The module continues to support Windows PowerShell 5.1 and PowerShell 7.

## [0.2.1] - 2026-12-11

### Changed

- `Invoke-WcmItem` now uses Regedit's per-user `LastKey` setting and opens a separate Registry Editor window. The module no longer requires RegJump on `PATH`.

### Compatibility

- `Invoke-WcmItem` may display the elevation prompt configured for Registry Editor on the local Windows installation. Opening Registry Editor can update its saved `LastKey` preference.

## [0.2.0] - 2026-12-11

### Added

- Typed `AppliesTo` conditions with property comparisons and `AllOf`/`AnyOf` composition.
- `SelectionMode` on command items, with public values `Single`, `Batch`, and `PerItem` mapped to the Shell's `MultiSelectModel` registry value.
- `ShowUacShield` for the Shell's visual shield indicator, plus validation against reserved Shell verb names.
- Public API and platform research guides, including examples for all exported commands and the `AppliesTo` DSL.

### Changed

- `Wcm.MenuItem` snapshots expose `SelectionMode`, `AppliesTo`, and `ShowUacShield` for supported items.
- `AppliesTo` strings are built from validated condition objects and converted to canonical Shell AQS.

### Compatibility

- Existing commands and parameters remain available. Creating new items with canonical or structural Shell verb names is now rejected; choose a custom key instead.
- `ShowUacShield` displays an indicator only. It does not elevate the command.

## [0.1.0] - 2026-12-10

### Added

- A PowerShell API for discovering, creating, editing, copying, moving, invoking, testing, and removing supported classic Windows Explorer context-menu commands and groups.
- Logical key paths, path completion, effective and physical registry scopes, and item snapshots with target, type, scope, and user metadata.
- Transactional registry mutations with validation of supported item layouts, `-WhatIf`, and `-Confirm` support.
- A Windows integration test suite that exercises the packaged module in Windows PowerShell 5.1 and PowerShell 7.

### Changed

- Replaced the previous `WindowsContextMenu*` command names with the shorter `Wcm` command family.
- Standardized item creation around `-Target` and `-Type` and added explicit `Scope` semantics.

### Removed

- The bundled RegJump executable. `Invoke-WcmItem` now requires a separately installed `regjump.exe` on `PATH` to open Registry Editor at an item.

### Compatibility

- This is the first release of the redesigned API. Scripts using the previous command names or parameter contract must be updated; see the README for the current command examples and behavior.
