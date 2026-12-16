# Changelog

All notable changes to this project are documented here.

## [Unreleased]

### Changed

- Started extracting the Windows transactional registry backend into the `Wcm.Windows` .NET assembly. The PowerShell module loads the compiled backend from packages and uses the same source as a development fallback.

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
