# PSWindowsContextMenuManager 0.3.0

Release date: 2026-12-16

Version 0.3.0 adds commands for reading and managing additional typed registry values on supported Windows Explorer context-menu items.

## Highlights

- Use `Get-WcmItemRegistryValue` to read one or all additional values from an item.
- Use `Set-WcmItemRegistryValue` to create or update an additional value with an explicit `-Name`, `-Kind`, and `-Value`.
- Use `Remove-WcmItemRegistryValue` to remove an additional value.
- Supported registry kinds are `String`, `ExpandString`, `DWord`, `QWord`, `MultiString`, and `Binary`.
- Additional values are retained when supported items are copied or moved.
- Write commands support `-WhatIf` and `-Confirm`.

## Compatibility and behavior

- The generic value commands do not create or remove item keys or subkeys. Use the existing item commands for menu structure.
- Built-in item properties and structural or alternate-handler values remain protected. Use `Get-WcmItem` and `Set-WcmItemProperty` for properties such as the display name, icon, `AppliesTo`, `Extended`, position, selection mode, and UAC shield.
- The API stores registry data; an arbitrary value does not guarantee that the Windows Shell recognizes or acts on it.
- Windows PowerShell 5.1 and PowerShell 7 remain supported.

## Validation

- Pester 5.7.1: 25 tests passed in PowerShell 7.
- Pester 5.7.1: 25 tests passed in Windows PowerShell 5.1.
- `Test-ModuleManifest` and `git diff --check` passed.
