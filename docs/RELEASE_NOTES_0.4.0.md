# PSWindowsContextMenuManager 0.4.0

Release date: 2026-12-17

Version 0.4.0 moves all menu logic into the `Wcm.Windows` .NET library and removes the metadata feature in favor of additional registry values. The cmdlets keep their parameters and output, so scripts that do not use metadata work unchanged.

## Breaking changes

- The metadata feature is removed. `New-WcmItem` no longer accepts `-Metadata`, `Set-WcmItemProperty` no longer accepts `-Metadata` or `-RemoveMetadataKey`, and `Wcm.MenuItem` no longer has a `Metadata` property. Store data on an item with `Set-WcmItemRegistryValue`.
- Existing `PSWindowsContextMenuManager.Metadata` values are kept. They are now ordinary additional values: `Get-WcmItemRegistryValue` reads them, copy and move keep them, and `Remove-WcmItemRegistryValue` removes them.
- `New-WcmCondition` validates a condition when it creates it, so an invalid condition fails there instead of in `New-WcmItem` or `Set-WcmItemProperty`.

## Highlights

- The `Wcm.Windows` library contains all menu behavior, ready to be reused by other front ends such as a future CLI:
  - `ContextMenuReader` reads items and their additional registry values.
  - `ContextMenuEditor` prepares every change as a `PendingMenuChange`, which describes the change and writes it only on `Commit()`.
  - `MenuCondition`, `MenuKeyPath`, `MenuRegistryValues` and `RegistryEditorLauncher` expose the condition, path, value and Registry Editor rules.
- The package includes the compiled library for Windows PowerShell 5.1 and PowerShell 7, so importing it does not compile code.
- Every write is validated completely before `-WhatIf` or `-Confirm` is shown.

## Install

Extract the `PSWindowsContextMenuManager` directory from the release ZIP into a directory on `$env:PSModulePath`, then run `Import-Module PSWindowsContextMenuManager`.

## Validation

- Pester 5.7.1: 49 tests passed in PowerShell 7.
- Pester 5.7.1: 49 tests passed in Windows PowerShell 5.1.
