# Usage Guide

This guide covers the public commands in `PSWindowsContextMenuManager`, with extra detail for building Shell `AppliesTo` conditions. The examples target Windows PowerShell 5.1 and PowerShell 7 on Windows.

## Import the module

From a repository checkout:

```powershell
Import-Module 'C:\path\to\PsWindowsContextMenuManager\PSWindowsContextMenuManager\PSWindowsContextMenuManager.psd1'
```

Check which commands are available:

```powershell
Get-Command -Module PSWindowsContextMenuManager
```

## Targets and registry scopes

`-Target` chooses the Shell object whose context menu receives the custom item:

| Target | Shell registration | Where it applies |
| --- | --- | --- |
| `File` | `*` | Selected files |
| `Directory` | `Directory` | Selected folders |
| `Desktop` | `Directory\Background` | Folder or desktop background |
| `Drive` | `Drive` | Disk drives |

Read commands default to `-Scope Effective`, which reads the merged `HKEY_CLASSES_ROOT` view. Mutations created by path default to `CurrentUser`, stored under `HKCU\Software\Classes`. Use `LocalMachine` for machine-wide entries; it may require an elevated PowerShell session.

When a snapshot from `Get-WcmItem` is piped into a mutation, its physical scope is retained. An item read from the effective view may be ambiguous if the same key exists in both physical hives; specify `-Scope CurrentUser` or `-Scope LocalMachine` to choose which registration to change.

## Create commands and groups

Create a command under a target:

```powershell
$item = New-WcmItem `
    -Target File `
    -Key InspectImage `
    -Name 'Inspect image' `
    -Command 'C:\Tools\InspectImage.exe "%1"' `
    -IconPath 'C:\Tools\InspectImage.ico'
```

The command string is stored literally. Explorer substitutes its Shell placeholders when invoking it. The module does not run the command while creating, reading, or editing the item.

Create a group and nested commands by using the parent item's logical key path:

```powershell
$group = New-WcmItem `
    -Target File `
    -Type Group `
    -Key ImageTools `
    -Name 'Image tools'

$null = New-WcmItem `
    -Target File `
    -ParentLiteralKeyPath ImageTools `
    -Key ConvertToWebP `
    -Name 'Convert to WebP' `
    -Command 'C:\Tools\ConvertImage.exe --format webp "%1"'
```

Groups can be nested: use a path such as `ImageTools\Advanced` for `-ParentLiteralKeyPath`. Keys are literal registry key segments; `/` and `\` are path separators. Tab completion suggests existing supported items and groups.

Preview a creation before writing it:

```powershell
New-WcmItem -Target File -Key Example -Name Example -Command 'tool.exe "%1"' -WhatIf
```

## Build `AppliesTo` conditions

`New-WcmCondition` returns a typed condition object. Pass it to `New-WcmItem -AppliesTo` or `Set-WcmItemProperty -AppliesTo`. The condition builder supports text properties, file size, and date properties.

### A single comparison

The concise form uses the comparison as the parameter name:

```powershell
$pngCondition = New-WcmCondition -Property FileExtension -Equal '.png'
$largeFileCondition = New-WcmCondition -Property Size -GreaterThan 1MB
```

The alternative generic form is also supported:

```powershell
$pngCondition = New-WcmCondition `
    -Property FileExtension `
    -Operator Equal `
    -Value '.png'
```

Available properties and comparisons:

| Property | Value type | Comparisons |
| --- | --- | --- |
| `FileExtension` | String, including the leading period | `Equal`, `NotEqual`, `GreaterThan`, `GreaterThanOrEqual`, `LessThan`, `LessThanOrEqual`, `StartsWith`, `EndsWith`, `Contains` |
| `FileName` | String | `Equal`, `NotEqual`, `GreaterThan`, `GreaterThanOrEqual`, `LessThan`, `LessThanOrEqual`, `StartsWith`, `EndsWith`, `Contains` |
| `ItemName` | String | `Equal`, `NotEqual`, `GreaterThan`, `GreaterThanOrEqual`, `LessThan`, `LessThanOrEqual`, `StartsWith`, `EndsWith`, `Contains` |
| `Size` | Integer bytes | `Equal`, `NotEqual`, `GreaterThan`, `GreaterThanOrEqual`, `LessThan`, `LessThanOrEqual` |
| `DateCreated` | .NET `DateTime` or `DateTimeOffset` | `Equal`, `NotEqual`, `GreaterThan`, `GreaterThanOrEqual`, `LessThan`, `LessThanOrEqual` |
| `DateModified` | .NET `DateTime` or `DateTimeOffset` | `Equal`, `NotEqual`, `GreaterThan`, `GreaterThanOrEqual`, `LessThan`, `LessThanOrEqual` |

Size values are bytes. PowerShell size literals make common values readable: `1KB`, `1MB`, and `1GB`. Text values are escaped and quoted by the module. Date values are converted to ISO format; a UTC `DateTime` keeps its `Z`, and a `DateTimeOffset` keeps its offset.

### Combine conditions with `-AllOf` and `-AnyOf`

Each script block must emit one or more `New-WcmCondition` objects. `AllOf` joins them with AND; `AnyOf` joins them with OR. Blocks can be nested to express mixed logic:

```powershell
$imageCondition = New-WcmCondition -AllOf {
    New-WcmCondition -AnyOf {
        New-WcmCondition -Property FileExtension -Equal '.png'
        New-WcmCondition -Property FileExtension -Equal '.jpg'
        New-WcmCondition -Property FileExtension -Equal '.webp'
    }

    New-WcmCondition -Property Size -GreaterThan 1MB
}
```

This means: show the command for PNG, JPG, or WebP files that are larger than 1 MB. The builder compiles the tree into a parenthesized AQS expression, avoiding ambiguous AND/OR precedence.

Conditions can use variables from the current PowerShell scope:

```powershell
$minimumSize = 5MB

$condition = New-WcmCondition -AllOf {
    New-WcmCondition -Property FileExtension -Equal '.zip'
    New-WcmCondition -Property Size -GreaterThan $minimumSize
}
```

Date comparisons accept .NET date objects and format them for AQS:

```powershell
$cutoff = [datetime]::SpecifyKind(
    [datetime]'2026-01-01T00:00:00',
    [DateTimeKind]::Utc
)

$recentCondition = New-WcmCondition -Property DateModified -GreaterThan $cutoff
```

### Create, inspect, change, and clear a condition

Attach the condition to a command:

```powershell
$condition = New-WcmCondition -AllOf {
    New-WcmCondition -Property FileExtension -Equal '.png'
    New-WcmCondition -Property Size -GreaterThan 1MB
}

$item = New-WcmItem `
    -Target File `
    -Key OptimizePng `
    -Name 'Optimize PNG' `
    -Command 'C:\Tools\OptimizePng.exe "%1"' `
    -AppliesTo $condition

$item.AppliesTo
```

`AppliesTo` on a snapshot is the stored AQS string. To replace the condition, build a new typed condition and set it:

```powershell
$item = $item | Set-WcmItemProperty -AppliesTo (
    New-WcmCondition -Property FileExtension -Equal '.png'
)
```

For `AnyOf`, use a block and emit each comparison inside it:

```powershell
$imageTypes = New-WcmCondition -AnyOf {
    New-WcmCondition -Property FileExtension -Equal '.png'
    New-WcmCondition -Property FileExtension -Equal '.jpg'
}

$item = $item | Set-WcmItemProperty -AppliesTo $imageTypes
```

Clear a condition by explicitly passing `$null`:

```powershell
$item = $item | Set-WcmItemProperty -AppliesTo $null
```

Raw AQS strings are not accepted as `-AppliesTo`. The module only accepts condition objects created by `New-WcmCondition`, which validates and escapes the supported inputs when it creates the condition. An invalid property, operator or value fails at `New-WcmCondition`, before any item is changed.

## Selection mode, Shift visibility, and the UAC shield

These are separate Shell properties:

```powershell
$item = New-WcmItem `
    -Target File `
    -Key InspectSelection `
    -Name 'Inspect selection' `
    -Command 'C:\Tools\Inspect.exe "%1"' `
    -SelectionMode PerItem `
    -Extended `
    -ShowUacShield
```

- `SelectionMode` accepts `Single`, `Batch`, or `PerItem` and maps to the Shell's `MultiSelectModel` values. It controls Shell activation policy; it does not change the command's argument parser. Validate argument forwarding for the command you register.
- `Extended` makes the root verb available through the Shift context menu. `Position` accepts `Top` or `Bottom` and applies to root items.
- `ShowUacShield` is available on commands and displays the Shell's shield indicator. It does **not** elevate the command or request administrator rights.

| Public `SelectionMode` | Shell `MultiSelectModel` |
| --- | --- |
| `Single` | `Single` |
| `Batch` | `Player` |
| `PerItem` | `Document` |

Set or clear these properties:

```powershell
$item = $item | Set-WcmItemProperty -SelectionMode Batch -ShowUacShield
$item = $item | Set-WcmItemProperty -SelectionMode '' -ShowUacShield:$false -Extended:$false
```

## Read and enumerate items

Read a specific item or list the direct children of a target:

```powershell
Get-WcmItem -Target File -LiteralKeyPath 'ImageTools\ConvertToWebP'
Get-WcmChildItem -Target File -Scope CurrentUser
Get-WcmChildItem -Target File -Scope CurrentUser -LiteralKeyPath ImageTools
```

Use `-Depth` to limit recursive traversal. `-Depth 0` returns direct children; `-Depth 1` includes the next level. `-Recurse` without a depth limit visits all supported descendants.

Snapshots are `Wcm.MenuItem` objects. Use `Select-Object *` to inspect every property, or select the usual identity and state fields:

```powershell
Get-WcmChildItem -Target File -Scope CurrentUser -Recurse
    | Select-Object Target, Type, Scope, KeyPath, Name, IsExtended, SelectionMode, AppliesTo
```

Groups expose `ChildCount`; commands expose `Command`. Both can expose `IconPath`, `Position`, `AppliesTo`, `IsExtended`, and `Scope`. Additional registry values are read with `Get-WcmItemRegistryValue`. Command-only fields such as `SelectionMode` and `ShowUacShield` are null/false for groups.

## Update labels, commands, and icons

Only explicitly supplied properties are changed. This preserves unrelated settings:

```powershell
$item = $item | Set-WcmItemProperty `
    -Name 'Optimize PNG image' `
    -IconPath 'C:\Tools\OptimizePng.ico'
```

## Read and manage additional registry values

`Get-WcmItemRegistryValue` reads named values stored on a supported item's root key, excluding properties managed by the regular item API. `Set-WcmItemRegistryValue` creates or replaces one value, and `Remove-WcmItemRegistryValue` removes one. These commands do not create subkeys; menu structure remains managed by `New-WcmItem`, `Copy-WcmItem`, `Move-WcmItem`, and `Remove-WcmItem`.

```powershell
$item = Get-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath 'ImageTools\OptimizePng'

$item | Set-WcmItemRegistryValue -Name NoWorkingDirectory -Kind String -Value ''
$item | Set-WcmItemRegistryValue -Name CommandFlags -Kind DWord -Value ([uint32] 0x20)

$item | Get-WcmItemRegistryValue
$item | Get-WcmItemRegistryValue -Name CommandFlags
$item | Remove-WcmItemRegistryValue -Name NoWorkingDirectory -WhatIf
```

The supported `-Kind` values are `String`, `ExpandString`, `DWord`, `QWord`, `MultiString`, and `Binary`. Their data must be a string, string array, 32-bit integer, 64-bit integer, or byte array as appropriate. `Get-WcmItemRegistryValue` returns `Wcm.ItemRegistryValue` objects with `Target`, `Type`, `Scope`, `KeyPath`, `RegistryPath`, `Name`, `Kind`, and `Value`. Without `-Name`, it lists every additional value. `Set` creates a missing value or replaces an existing one; both write commands support `-WhatIf` and `-Confirm`.

The cmdlets reject names already handled by item properties, including the default display name, `Icon`, `MUIVerb`, `Extended`, `Position`, `AppliesTo`, `SubCommands`, `MultiSelectModel`, and `HasLUAShield`. Values that hide a verb from the menu (`ProgrammaticAccessOnly`, `LegacyDisable`) and alternate handler layouts such as `ExplorerCommandHandler` and `ExtendedSubCommandsKey` remain unsupported. Other named values are retained during item copy and move, and remain visible to the item reader. Windows only acts on names and data types it recognizes; storing an arbitrary value does not make it a Shell feature.

Versions up to 0.3.0 stored user metadata as JSON in a `PSWindowsContextMenuManager.Metadata` value. That value is now an ordinary additional value: read it with `Get-WcmItemRegistryValue -Name PSWindowsContextMenuManager.Metadata` and delete it with `Remove-WcmItemRegistryValue`.

For the Shell's verb layout and special values, see Microsoft's [Creating Shortcut Menu Handlers](https://learn.microsoft.com/en-us/windows/win32/shell/context-menu-handlers). The six value kinds map to the .NET [`RegistryValueKind`](https://learn.microsoft.com/en-us/dotnet/api/microsoft.win32.registryvaluekind) types.

Clear a property with its documented empty form: `-IconPath ''`, `-Position ''`, `-SelectionMode ''`, `-AppliesTo $null`, or `-ShowUacShield:$false`. Clear the Shift marker with `-Extended:$false`.

## Copy, move, and remove

Copy and move accept either a path or a pipeline snapshot. The destination path includes the final key name:

```powershell
$copy = $item | Copy-WcmItem -DestinationKeyPath 'ImageTools\OptimizePngCopy' -WhatIf
$moved = $item | Move-WcmItem -DestinationKeyPath 'ImageTools\OptimizePng'
```

By default, the destination inherits the source target and physical scope. Override those with `-DestinationTarget` and `-DestinationScope`. A populated group can only be removed with `-Recurse`:

```powershell
$group | Remove-WcmItem -Recurse -WhatIf
```

Review the preview, then rerun the command without `-WhatIf` to perform the change. All mutation commands support `-WhatIf` and `-Confirm`. Each operation processes one item at a time in a registry transaction.

## Test item kinds and paths

These commands return one Boolean result per path and can take arrays from the pipeline:

```powershell
'ImageTools', 'ImageTools\OptimizePng'
    | Test-WcmKeyPath -Target File -Scope CurrentUser

Test-WcmGroupItem -Target File -LiteralKeyPath ImageTools
Test-WcmCommandItem -Target File -LiteralKeyPath 'ImageTools\OptimizePng'
```

Split a logical path into its parent or leaf, and resolve a supported item to its registry path:

```powershell
Split-WcmKeyPath -LiteralKeyPath 'ImageTools\OptimizePng'
Split-WcmKeyPath -LiteralKeyPath 'ImageTools\OptimizePng' -Leaf
ConvertTo-WcmRegistryPath -Target File -Scope CurrentUser -LiteralKeyPath 'ImageTools\OptimizePng'
```

`ConvertTo-WcmRegistryPath -Target File` without `-LiteralKeyPath` returns the class root. When a literal key path is provided, it must identify a supported item.

## Open the registry entry

`Invoke-WcmItem` opens a separate Registry Editor window at the supported item's key; it never runs the registered command and does not require RegJump. It sets Regedit's per-user `LastKey` value before starting `regedit.exe /m`. Windows may show its own elevation prompt when Regedit starts, depending on the local Windows configuration. Regedit may update `LastKey` again when the window closes.

```powershell
Invoke-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath 'ImageTools\OptimizePng'
```

## Reserved names and ownership

The module rejects canonical Shell verbs and structural names such as `open`, `edit`, `print`, `command`, and `shellex`. Pick a custom key such as `OpenInEditor` instead. It only modifies registrations that match its supported static command or group format; a familiar display name alone does not make another program's registration safe to edit.
