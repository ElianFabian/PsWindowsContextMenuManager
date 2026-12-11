# PSWindowsContextMenuManager 0.2.1

## Changes

- `Invoke-WcmItem` now opens Registry Editor at the selected menu item's registry key by setting Regedit's per-user `LastKey` value and starting `regedit.exe /m`.
- Removed the runtime dependency on Sysinternals RegJump. RegJump is not included in this release package.
- Updated the usage guide and command reference to explain Registry Editor navigation and its `LastKey` behavior.

## Compatibility notes

- Windows may display the elevation prompt configured for Registry Editor on the local installation.
- Regedit may update its saved `LastKey` value when the window closes.
- All other public APIs remain compatible with 0.2.0.

## Validation

- Pester 5.7.1: 22 tests passed in PowerShell 7.
- Pester 5.7.1: 22 tests passed in Windows PowerShell 5.1.
