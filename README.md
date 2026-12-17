# PsWindowsContextMenuManager

Create and manage classic Windows Explorer context menu commands and local cascading groups from PowerShell. A menu item has a logical key path, an Explorer target, a physical or effective registry scope, and optional additional registry values. The module recognizes existing entries written in the same format.

## Install

Use Windows PowerShell 5.1 or PowerShell 7 on Windows.

To install a release, download `PSWindowsContextMenuManager-<version>.zip` from the [releases page](https://github.com/ElianFabian/PsWindowsContextMenuManager/releases). Extract its `PSWindowsContextMenuManager` directory into a directory on `$env:PSModulePath`, then import the module by name. The package includes the compiled `Wcm.Windows` library for both PowerShell editions, so it does not need the .NET SDK.

```powershell
Import-Module PSWindowsContextMenuManager
Get-Command -Module PSWindowsContextMenuManager
```

To use a source checkout instead, import the manifest directly. Without a built library, the module compiles the `Wcm.Windows` sources when it is imported.

```powershell
Import-Module .\PSWindowsContextMenuManager\PSWindowsContextMenuManager.psd1
```

Removing the module files leaves existing Explorer registrations in place.

## Create and edit a menu

This example adds a Shift-only file menu for the current user. Choose unused keys. The command line is stored literally and Explorer supplies the selected file as `%1`.

```powershell
$group = New-WcmItem -Target File -Type Group -Key MyTextTools -Name 'Text tools' -Extended
$item = New-WcmItem -Target File -ParentLiteralKeyPath MyTextTools -Key OpenText -Name 'Open as text' -Command 'notepad.exe "%1"'

Get-WcmChildItem -Target File -Scope CurrentUser -LiteralKeyPath MyTextTools
$item | Set-WcmItemProperty -Name 'Open in Notepad'
Get-WcmChildItem -Target File -Scope CurrentUser -Recurse
    | Where-Object { $_.Type -eq 'Command' -and $_.KeyPath -like 'MyTextTools\*' }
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

See the [Usage Guide](docs/USAGE-GUIDE.md) for examples covering every public command, nested menus, additional registry values, scope behavior, mutations, and the `AppliesTo` condition DSL.

A command exposes `Command`, `SelectionMode`, `AppliesTo`, and `ShowUacShield`. `ShowUacShield` displays an indicator only; it does not elevate the command. Build a comparison with `New-WcmCondition -Property FileExtension -Equal '.png'`, then combine comparisons in `-AllOf` or `-AnyOf` script blocks. A group exposes `ChildCount` and has no selection mode. `Single` restricts the verb to one selected object, `Batch` maps to the Shell's `Player` model, and `PerItem` maps to `Document`. This controls Shell activation policy; it does not by itself make a script accept a batch of paths. Clear an explicit command selection mode with `Set-WcmItemProperty -SelectionMode ''`. On each item `IsExtended` describes its own Shift marker. A child of a Shift-only group can therefore have `IsExtended = $false`. Clear root flags with `-Extended:$false` or `-Position ''`. Clear an icon with `-IconPath ''`. Read all snapshot properties with `Select-Object *`.

## Registry safety

Each item mutation uses one Windows registry transaction, including destination verification and source removal during a move. A failed operation rolls back the item and its newly created containers. Multiple pipeline inputs are processed individually. Every command that writes (`New-WcmItem`, `Set-WcmItemProperty`, `Copy-WcmItem`, `Move-WcmItem`, `Remove-WcmItem`, `Set-WcmItemRegistryValue` and `Remove-WcmItemRegistryValue`) supports `-WhatIf` and `-Confirm`. Each change is validated completely before `-WhatIf` or `-Confirm` is shown, so a preview reports the same errors as the real command.

The classifier checks the verb and its implementation keys before editing. A supported group can list a recognized child alongside an unknown sibling, but a transfer or recursive removal of the group fails if it would affect that sibling. A matching label or registry value alone gives no authority to modify a key. This applies to entries created by other tools as well. [Windows transacted registry operations](https://learn.microsoft.com/en-us/windows/win32/api/winreg/nf-winreg-regopenkeytransactedw)

## Tests

Run `.\tests\Invoke-Tests.ps1` from Windows PowerShell 5.1 and from PowerShell 7. The runner imports an extracted module ZIP and runs every `*.Tests.ps1` file with Pester: `ContextMenuReader.Tests.ps1` and `ContextMenuEditor.Tests.ps1` cover the menu rules through the .NET API, and `Menu.Tests.ps1` covers only the PowerShell layer: exports, packaging, parameter binding, pipeline input, `-WhatIf`, snapshots, completion and output objects. It can also load a specific Pester installation with `-PesterManifest`.

Each integration case redirects all three scopes to a unique `HKCU\Software\Wcm.Tests.<guid>` fixture outside Explorer's classes. The suite verifies the fixture owner and an adjacent sentinel before cleanup. The suite exercises rollback after partial writes, concurrent creation, access denied, ambiguous scopes, unknown descendants and raw registry value types. The Registry Editor test sets `LastKey` and checks the prepared process without starting Regedit, so the suite can run unattended.

## Windows .NET backend

All of the tool's behavior lives in the `Wcm.Windows` .NET library, so other front ends, such as a planned CLI, can reuse it. The PowerShell module is a thin layer over it: it binds parameters and the pipeline, asks for `ShouldProcess` confirmation, completes paths and shapes output objects.

- `ContextMenuReader` reads items (`GetItem`, `TryGetItem`, `GetChildItems`) as `ContextMenuItem` snapshots, including each item's additional registry values.
- `ContextMenuEditor` creates, updates, copies, moves and removes items and sets or removes additional registry values. Each `Prepare…` method validates the request in a registry transaction and returns a `PendingMenuChange` that describes the change (`Action`, `Target`) and writes it only on `Commit()`.
- `MenuCondition` builds validated `AppliesTo` conditions; `MenuKeyPath` and `MenuRegistryValues` hold the path and value rules; `RegistryEditorLauncher` opens Registry Editor at a key.

This example uses the library directly, without the cmdlets:

```csharp
using Wcm.Windows;

var reader = new ContextMenuReader();
foreach (ContextMenuItem item in reader.GetChildItems(MenuTarget.File, null, MenuScope.CurrentUser, int.MaxValue))
    Console.WriteLine($"{item.KeyPath}: {item.Name}");

var changes = new MenuItemChanges { Name = "Open as text", Command = "notepad.exe \"%1\"" };
using (var pending = new ContextMenuEditor().PrepareCreate(MenuTarget.File, MenuScope.CurrentUser, null, "OpenText", MenuItemType.Command, changes))
{
    Console.WriteLine($"{pending.Action}: {pending.Target}");   // Ask for confirmation here.
    ContextMenuItem created = pending.Commit();
}
```

By default the API uses the standard class registrations; pass a `MenuRegistryRoot` for each scope to use other locations, such as an offline hive loaded under `HKEY_USERS`. PowerShell 5.1 loads its `net452` build; PowerShell 7 loads its `netstandard2.0` build. See [Windows backend development](docs/WINDOWS-BACKEND.md) for the build and packaging flow.
