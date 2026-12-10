# Changelog

All notable changes to this project are documented here.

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
