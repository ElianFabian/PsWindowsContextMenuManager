# PsWindowsContextMenuManager

Create and manage classic Windows Explorer context menu commands and local cascading groups from PowerShell. A menu item has a logical key path, an Explorer target, a physical or effective registry scope, and optional metadata. The module recognizes existing entries written in the same format.

## Import

Use Windows PowerShell 5.1 or PowerShell 7 on Windows. From this checkout run:

```powershell
Import-Module .\PSWindowsContextMenuManager\PSWindowsContextMenuManager.psd1
Get-Command -Module PSWindowsContextMenuManager
```

For installation by name, copy the inner `PsWindowsContextMenuManager` directory to a directory on `$env:PSModulePath`. Removing the module files leaves existing Explorer registrations in place.

## Create and edit a menu

This example adds a Shift-only file menu for the current user. Choose unused keys. The command line is stored literally and Explorer supplies the selected file as `%1`.

```powershell
$group = New-WcmItem -Target File -Type Group -Key MyTextTools -Name 'Text tools' -Extended
$item = New-WcmItem -Target File -ParentLiteralKeyPath MyTextTools -Key OpenText -Name 'Open as text' -Command 'notepad.exe "%1"' -Metadata @{ Project = 'TextTools' }

Get-WcmChildItem -Target File -Scope CurrentUser -LiteralKeyPath MyTextTools
$item | Set-WcmItemProperty -Name 'Open in Notepad'
Get-WcmChildItem -Target File -Scope CurrentUser -Recurse
    | Where-Object { $_.Metadata['Project'] -eq 'TextTools' }
    | Select-Object Name, Target, Type, Scope, KeyPath

$group | Remove-WcmItem -Recurse -WhatIf
# Run the following to remove this example after inspecting the preview.
$group | Remove-WcmItem -Recurse
```

The child listing initially displays:

```text
Target Type    KeyPath              Name
------ ----    -------              ----
File   Command MyTextTools\OpenText Open as text
```

Tab completes supported logical paths. Parent parameters suggest groups. Copy and move accept the final logical destination, including the new leaf name.

## Targets and scopes

| Target | Registry class |
| --- | --- |
| `File` | `*` |
| `Directory` | `Directory` |
| `Desktop` | `Directory\Background` (the historical folder-background target) |
| `Drive` | `Drive` |

Read commands default to `Effective`, the merged `HKEY_CLASSES_ROOT` view. Mutations by path default to `CurrentUser` under `HKCU\Software\Classes`. Select `LocalMachine` for machine registrations and use an account with the required registry permissions. Piping a physically scoped item preserves its scope. An effective item with a machine-side registration requires an explicit physical scope before a mutation. The library uses the 64-bit registry view on 64-bit Windows.

## Commands

| Commands | Behavior |
| --- | --- |
| `Get-WcmItem`, `Get-WcmChildItem` | Read snapshots or enumerate supported children. `-Depth 0` lists direct children. `-Recurse` visits descendants. |
| `New-WcmItem`, `Set-WcmItemProperty` | Create or update an item. Use `-Target` for its Explorer context and `-Type Command` or `-Type Group` at creation. Commands support `-SelectionMode Single`, `Batch`, or `PerItem`, `-ShowUacShield`, and an `AppliesTo` condition built with `New-WcmCondition`. |
| `Get-WcmItemRegistryValue`, `Set-WcmItemRegistryValue`, `Remove-WcmItemRegistryValue` | Read, create/update, or remove additional typed registry values on a supported item. Built-in properties remain managed by `Get-WcmItem` and `Set-WcmItemProperty`. |
| `Copy-WcmItem`, `Move-WcmItem` | Copy, move or rename a supported subtree. The destination inherits the source's target and physical scope. Supply `-DestinationTarget` or `-DestinationScope` to override either. |
| `Remove-WcmItem` | Remove a supported item. Populated groups require `-Recurse`. |
| `Test-WcmKeyPath`, `Test-WcmCommandItem`, `Test-WcmGroupItem` | Return one Boolean per path. Access errors are reported separately. |
| `Split-WcmKeyPath`, `ConvertTo-WcmRegistryPath` | Split a literal logical path or resolve a supported path to its registry location. |
| `Invoke-WcmItem` | Open a separate Registry Editor window at an item's key. It uses Regedit's per-user `LastKey` setting and does not require RegJump. |

See the [Usage Guide](docs/USAGE-GUIDE.md) for examples covering every public command, nested menus, metadata, additional registry values, scope behavior, mutations, and the `AppliesTo` condition DSL.

A command exposes `Command`, `SelectionMode`, `AppliesTo`, and `ShowUacShield`. `ShowUacShield` displays an indicator only; it does not elevate the command. Build a comparison with `New-WcmCondition -Property FileExtension -Equal '.png'`, then combine comparisons in `-AllOf` or `-AnyOf` script blocks. A group exposes `ChildCount` and has no selection mode. `Single` restricts the verb to one selected object, `Batch` maps to the Shell's `Player` model, and `PerItem` maps to `Document`. This controls Shell activation policy; it does not by itself make a script accept a batch of paths. Clear an explicit command selection mode with `Set-WcmItemProperty -SelectionMode ''`. On each item `IsExtended` describes its own Shift marker. A child of a Shift-only group can therefore have `IsExtended = $false`. Clear root flags with `-Extended:$false` or `-Position ''`. Clear an icon with `-IconPath ''`. Read all snapshot properties with `Select-Object *`.

## Registry safety

Each item mutation uses one Windows registry transaction, including destination verification and source removal during a move. A failed operation rolls back the item and its newly created containers. Multiple pipeline inputs are processed individually. All five mutation commands support `-WhatIf` and `-Confirm`.

The classifier checks the verb and its implementation keys before editing. A supported group can list a recognized child alongside an unknown sibling, but a transfer or recursive removal of the group fails if it would affect that sibling. A matching label or metadata value alone gives no authority to modify a key. This applies to entries created by other tools as well. [Windows transacted registry operations](https://learn.microsoft.com/en-us/windows/win32/api/winreg/nf-winreg-regopenkeytransactedw)

## Tests

Run `.\tests\Invoke-Tests.ps1` from Windows PowerShell 5.1 and from PowerShell 7. The runner imports an extracted module ZIP and uses Pester. It can also load a specific Pester installation with `-PesterManifest`.

Each integration case redirects all three scopes to a unique `HKCU\Software\Wcm.Tests.<guid>` fixture outside Explorer's classes. The suite verifies the fixture owner and an adjacent sentinel before cleanup. It exercises rollback after partial writes, concurrent creation, ambiguous scopes, unknown descendants and raw registry value types. Navigation uses a test double so the suite can run unattended.

## Windows .NET backend

The `Wcm.Windows` project contains the Windows registry transaction and storage layer shared by the module and the planned CLI. PowerShell 5.1 loads its `net452` build; PowerShell 7 loads its `netstandard2.0` build. The module's cmdlets remain the PowerShell-facing API and preserve their current pipeline and `ShouldProcess` behavior. See [Windows backend development](docs/WINDOWS-BACKEND.md) for the build and packaging flow.
