# PSWindowsContextMenuManager project assessment

> Historical baseline assessment from 10 December 2026. Its findings describe the pre-0.1.0 code and were addressed by the 0.1.0 release and later work. It is retained as project history, not as the current implementation status. See the [Usage Guide](USAGE-GUIDE.md) and [Changelog](../CHANGELOG.md) for the current API and version history.

Reviewed on 10 December 2026 against commit `bbd8be9423301edd07e43c6072e625693fe48788`. The checkout and the configured GitHub remote both pointed to that commit on `main`. The remote advertised one branch and no tags.

**Implementation update.** The working tree now implements the 13-command contract below. The findings and source links referring to the audited commit describe the baseline. For installation, registry transaction behavior and executable tests, see the [README](../README.md) and [test suite](../tests/Menu.Tests.ps1).

**Release assessment at the time of this audit.** The module could inspect a subset of real Explorer registrations in PowerShell 7. Its central workflow broke at creation. Import dropped public commands, three exported commands did nothing, copy rejected ordinary items, and removal could recursively delete entries that enumeration failed to show. The [completion plan](COMPLETION-PLAN.md) records the implementation order and acceptance checks used to address that baseline.

## What the module manages

The module manages custom context menu items in the two registry layouts its writers produce. Existing compatible items qualify regardless of which script created them. Lookup, listing, Tab completion and mutations use the same definition. A Shift-only item qualifies even when hidden on an ordinary right-click.

The project gives a PowerShell user a logical path for a Windows Explorer context-menu entry. For example, `Tools\Inspect` under `File` maps to `Registry::HKEY_CLASSES_ROOT\*\Shell\Tools\Shell\Inspect`. The key segment identifies the verb. Its display label can change independently. The intended lifecycle is to create a command or cascading group, inspect or enumerate it, edit or relocate it, and remove it.

| Current module `-Type` | Current class under `HKEY_CLASSES_ROOT` | What the user selects |
| --- | --- | --- |
| `File` | `*` | A file, across file types |
| `Directory` | `Directory` | A folder itself |
| `Desktop` | `Directory\background` | The background of a file folder. The name suggests a desktop-only target, for which Windows defines `DesktopBackground` separately. |
| `Drive` | `Drive` | A drive |

Preserve the existing `Desktop` mapping for existing scripts. Document its reach, add an unambiguous directory-background name if needed, and give a desktop-only target its own explicit name and Explorer test. A silent remap would make existing registrations appear to vanish. [Current mapping](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Private/Get-WindowsContextMenuTypeRegistryPath.ps1) · [Microsoft's predefined Shell objects](https://learn.microsoft.com/en-us/windows/win32/shell/reg-shell-exts)

The module implements two registry layouts. A command stores its label in the verb's unnamed value and its command line in the unnamed value of the `Command` subkey. A group stores its label in `MUIVerb`, adds `Subcommands`, and keeps children under a nested `Shell` key. Both can carry `Icon`. The creation interface reserves `Extended` and `Position` for root items. The existing readers can also recognize entries written by other software. Recognition currently checks the presence of a few keys or values and conveys neither ownership nor permission to delete other data below them. [Command writer](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Private/New-WindowsContextMenuRegistryCommandItem.ps1) · [Group writer](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Private/New-WindowsContextMenuRegistryGroupItem.ps1) · [Root properties](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Private/Set-WindowsContextMenuRootProperties.ps1)

The companion project's JSON and XML examples describe the same menu tree. For example, `file_utils\read_content` is a command inside a Shift-only file group. The JSON `Options` array and the XML child elements both become entries under the group's local `shell` key. Existing registrations can be read directly without the definition file. The stored properties establish compatibility with the format. Identical registry data can be written by another script, so authorship cannot be inferred. [Companion writer](https://github.com/ElianFabian/Windows-ContextMenuManager/blob/9ca523c121bfd2e9d72670699e0ac49ac6359152/Modules/ContextMenuManager.psm1#L24-L86) · [JSON example](https://github.com/ElianFabian/Windows-ContextMenuManager/blob/9ca523c121bfd2e9d72670699e0ac49ac6359152/Resource/context-menu-items.json) · [XML example](https://github.com/ElianFabian/Windows-ContextMenuManager/blob/9ca523c121bfd2e9d72670699e0ac49ac6359152/Resource/context-menu-items.xml)

## What was verified

The audited commit has 23 tracked files, including one module loader, 13 public PowerShell files, six private PowerShell files, and a bundled executable with its EULA. The most recent commit, dated 29 February 2024, renamed and reorganized the public interface. The loader recursively dot-sources scripts, reports import errors, continues, and derives its exports from public filenames. The module reports version `0.0`. [Module loader](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PSWindowsContextMenuManager/PSWindowsContextMenuManager.psm1)

| Check | Result at the audited commit |
| --- | --- |
| Parse all 20 PowerShell files and import by explicit `.psm1` path in a clean x64 PowerShell 7.6.9 process | 19 files parsed. `New-WindowsContextMenuItem` failed. The module still loaded and exported 12 of the 13 intended names. |
| Repeat in x64 Windows PowerShell 5.1.26100.9818 | 17 files parsed. `New-WindowsContextMenuItem`, `Get-WindowsContextMenuItem` and `Get-WindowsContextMenuChildItem` failed. A normal import outside the sandbox confirmed 10 exports. |
| Read the four class roots in PowerShell 7 | All four resolved. Top-level enumeration returned 3 recognized entries for File, 11 for Directory, 8 for Desktop and 14 for Drive on this machine. Directory had 13 raw child keys. These counts describe the fixture available on this host. |
| Test one recognized item followed by one absent item | Separate calls returned `True, False`. Passing the same pair as an array to `Test-WindowsContextMenuKeyPath` returned `True, True`. |
| Enumerate a command and missing items | Asking for children of a command returned the command itself. One missing path produced no items. Passing two missing paths together reached `Get-WindowsContextMenuItem` and raised a resolution error. |
| Exercise unfinished commands and copy validation | `Move`, `Set` and `Split` returned without output when called without arguments. Copying a recognized command reported that the source did not exist, before reaching the provider. The provider copy operation was replaced with a test double. |
| Trace ambiguous removal | With both item predicates set to true and the provider removal replaced with a recorder, a call without `-Recurse` requested recursive removal. |

The runtime checks used read-only access to existing registrations and in-memory substitutes for provider mutations. They did not exercise a live create, edit, copy, move or delete, launch RegJump, or establish Explorer rendering. The findings below identify where behavior follows from source inspection. The plan includes the registry and UI checks needed to establish those outcomes.

## Public command inventory

All 13 intended public names appear below. A function can import successfully even when a command it depends on failed to load.

| Command | Behavior and completion work |
| --- | --- |
| [ConvertTo-WindowsContextMenuRegistryPath](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/ConvertTo-WindowsContextMenuRegistryPath.ps1) | `-Type` alone returns a class root. With a key, it builds the path, checks existence and requires a recognized item. Creation and copy need to build paths for items that do not yet exist. Preserve the existing public lookup contract while separating the internal steps. |
| [Split-WindowsContextMenuKeyPath](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Split-WindowsContextMenuKeyPath.ps1) | Declares path, parent and leaf parameters and contains only a TODO. Define a default operation, mutually exclusive switches, and the parent of a single segment. |
| [Test-WindowsContextMenuKeyPath](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Test-WindowsContextMenuKeyPath.ps1) | Loops over `$keyPath` but resolves the entire `$LiteralKeyPath` array each time. Any successful lookup can make every result true. Fix per-input resolution and distinguish a missing item from a failed read. |
| [Test-WindowsContextMenuCommandItem](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Test-WindowsContextMenuCommandItem.ps1) | Checks for a `Command` subkey. An empty command or delegated implementation can satisfy this test. Reuse one classifier and define when a registration is editable. |
| [Test-WindowsContextMenuGroupItem](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Test-WindowsContextMenuGroupItem.ps1) | Checks for a `Subcommands` value and a `Shell` child. Its test can succeed alongside the command test. Distinguish the supported local cascade from a mixed or externally referenced one. |
| [Get-WindowsContextMenuItem](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Get-WindowsContextMenuItem.ps1) | Reads one object per recognized input on PowerShell 7. Returns `Key`, `KeyPath`, `RegistryPath`, `Type`, `IconPath`, `Position`, `IsExtended` and `Name`, plus `Command` or `ChildCount`. In this implementation `Type` describes the Explorer target. Migrate that value to `Target` and expose the command/group distinction as `Type`. Groups currently win ties. |
| [Get-WindowsContextMenuChildItem](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Get-WindowsContextMenuChildItem.ps1) | Lists recognized children and can emit a flat recursive result. Tests an entire input array as a condition, buffers descendants, and suppresses lookup/enumeration errors. Specify handling of leaves, missing paths, ordering and the interaction of `-Depth` with `-Recurse`. |
| [New-WindowsContextMenuItem](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/New-WindowsContextMenuItem.ps1) | Fails to parse. The intended path creates a verb, writes its properties and reads it back. Root binding, parent type, command validation, collisions and partial writes also need fixes after parsing is repaired. |
| [Set-WindowsContextMenuItemProperty](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Set-WindowsContextMenuItemProperty.ps1) | Empty function. Define updates to labels, command text, icons and root flags, including how to clear optional values while preserving omitted properties. |
| [Copy-WindowsContextMenuItem](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Copy-WindowsContextMenuItem.ps1) | Requires the source to pass both item tests. It then resolves the destination as an existing item and delegates to recursive `Copy-Item`. The declared result object has no corresponding successful output path. |
| [Move-WindowsContextMenuItem](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Move-WindowsContextMenuItem.ps1) | Empty function. Needs a destination contract shared with copy, source preservation on failure, and a result that identifies the new location. |
| [Remove-WindowsContextMenuItem](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Remove-WindowsContextMenuItem.ps1) | Deletes through recursive provider calls. Its command-first branch and its group-emptiness check can both bypass the intended protection for child data. |
| [Invoke-WindowsContextMenuItem](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Invoke-WindowsContextMenuItem.ps1) | Opens Registry Editor at the item's key using RegJump. Help must make that effect explicit. Stop on failed resolution and handle an unavailable helper or failed process. |

## Proposed public API

The module now implements the following 13 commands with the `Wcm` noun prefix. The preceding inventory describes the audited baseline.

### The menu item

`Wcm.MenuItem` is the PowerShell type name of a `PSCustomObject` snapshot. Reading an item and completing a successful create, edit, copy or move all produce this shape.

| Properties | Meaning |
| --- | --- |
| `Target`, `Type` | `Target` identifies the Explorer context and is available on every descendant. `Type` identifies the kind of element and is either `Command` or `Group`. |
| `Key`, `KeyPath`, `ParentKeyPath`, `Name` | The key is one path segment. The logical path uses backslashes. A root item's parent path is the empty string. The display name can be edited independently. |
| `Scope`, `RegistryPath` | The registry view and path used to read the snapshot. Together with `Target` and `KeyPath`, they distinguish identically named entries. |
| `IconPath`, `Position`, `IsExtended` | The item's own icon, placement and Shift marker. In this format only root items can set placement and the Shift marker. Children of a Shift-only group can have `IsExtended = $false`. |
| `Command` or `ChildCount` | A command exposes its stored command line. A group exposes the number of supported direct children. |
| `Metadata` | A string-to-string dictionary. An item without stored metadata returns an empty dictionary. Children have their own dictionaries. |

### Parameters shared by the commands

- **Target.** Use `-Target File`, `Directory`, `Desktop` or `Drive`. When migrating from the long command names, change `-Type File` to `-Target File` and `-ItemType Group` to `-Type Group`. For objects, read the Explorer context from `.Target` and the element kind from `.Type`. The historical `Desktop` value maps to `Directory\Background`. A separately named desktop-only target would use `DesktopBackground` and needs its own Explorer test.
- **Scope.** Lookups and listings default to `Effective`, the merged `HKEY_CLASSES_ROOT` view. `CurrentUser` addresses `HKCU\Software\Classes` and `LocalMachine` addresses `HKLM\Software\Classes`. Creation and path-based mutations default to `CurrentUser`. Copy and move take their source from the requested physical scope and default the destination to that same scope and target. An explicit `-DestinationScope` or `-DestinationTarget` overrides the corresponding default. All writes go through a physical store.
- **Pipeline input.** For edit, copy, move and remove, a `Wcm.MenuItem` can be piped or passed to `-InputObject` in place of the source target and path. A physically scoped item carries its source scope. For an `Effective` item, reopen and validate the physical registration before writing. If the source is ambiguous, require an explicit physical `-Scope`. A machine write requires an explicit machine scope or a physically machine-scoped input. Reject a conflicting scope on a physically scoped input.
- **Metadata.** `-Metadata` on creation initializes the dictionary. On edit it merges supplied keys. `-RemoveMetadataKey` removes the named keys. Store the dictionary as JSON in one optional `REG_SZ` value named `PSWindowsContextMenuManager.Metadata` on the item. Remove that value when the dictionary becomes empty. Copy and move preserve metadata. An item must pass the supported-layout check independently of its metadata.

### Commands and results

In the table, *lookup* means `-Target <target> -LiteralKeyPath <path> [-Scope <scope>]`. *Source* means the same parameters for an existing item or a menu item supplied via `-InputObject`. All five mutation commands support `-WhatIf` and `-Confirm`.

| Proposed command | Inputs and behavior | Success output |
| --- | --- | --- |
| `Get-WcmItem` | Lookup. Accepts one or more literal paths. | One `Wcm.MenuItem` per resolved path |
| `Get-WcmChildItem` | `-Target`, optional `-LiteralKeyPath`, `-Scope`, `-Recurse`, `-Depth`. Omit the path to list the target root. | Stream of `Wcm.MenuItem` |
| `New-WcmItem` | `-Target -Key -Name`. Commands take `-Command` and default to `-Type Command`. Groups take `-Type Group`. Optional `-Scope`, `-IconPath` and `-Metadata`. Supply `-ParentLiteralKeyPath` for a child or use root options `-Extended` and `-Position Top/Bottom`. | Created item |
| `Set-WcmItemProperty` | Source plus the fields to change. Supports `-Name`, `-Command`, `-IconPath`, `-Extended`, `-Position`, `-Metadata` and `-RemoveMetadataKey`. Kind and root restrictions apply. Use `-Extended:$false` to clear the Shift marker. | Updated item |
| `Copy-WcmItem` | Source and `-DestinationKeyPath` specifying the final logical key. Optional `-DestinationTarget` and `-DestinationScope`. Preserve the existing `-DestinationType` spelling as a parameter alias. | Destination item |
| `Move-WcmItem` | Same transfer inputs as copy. Moving to a new key under the same parent renames it. | Destination item |
| `Remove-WcmItem` | Source and optional `-Recurse`. A populated group requires recursion and every affected descendant must be safe to remove. | No output |
| `Test-WcmKeyPath` | Lookup. Tests membership in the supported menu formats. | One Boolean per path |
| `Test-WcmCommandItem` | Lookup. Tests for a supported command. | One Boolean per path |
| `Test-WcmGroupItem` | Lookup. Tests for a supported local group. | One Boolean per path |
| `ConvertTo-WcmRegistryPath` | Lookup. Omit the logical path to return the target class root in the requested view. | Registry path string |
| `Split-WcmKeyPath` | `-LiteralKeyPath` with `-Parent` (default) or `-Leaf`. Splits a logical path entirely in memory. | String |
| `Invoke-WcmItem` | Lookup. Opens Registry Editor at the supported item's key. | No item output |

For example, the following proposed calls create a file menu group, add an annotated command and preview removal of matching commands. Each registry write in the example addresses the current user's store.

```powershell
New-WcmItem -Target File -Type Group -Key Tools -Name 'My tools' -Extended
New-WcmItem -Target File -ParentLiteralKeyPath Tools -Key Inspect -Name 'Inspect file' -Command 'inspector.exe "%1"' -Metadata @{ Project = 'DevTools' }

Get-WcmChildItem -Target File -Scope CurrentUser -LiteralKeyPath Tools -Recurse
    | Where-Object { $_.Type -eq 'Command' -and $_.Metadata['Project'] -eq 'DevTools' }
    | Remove-WcmItem -WhatIf
```

Logical-path Tab completion uses the bound target and scope. Filtering by target, kind, Shift flag or metadata uses ordinary PowerShell properties and `Where-Object`.

### Editing an existing menu item

`Set-WcmItemProperty` updates the supplied properties of a supported command or group and returns a fresh snapshot. For the `Tools` group and `Tools\Inspect` command created above, these are independent examples.

```powershell
# Change the Explorer label and icon while keeping the same logical key.
Set-WcmItemProperty -Target File -LiteralKeyPath 'Tools\Inspect' -Name 'Inspect contents' -IconPath 'C:\Icons\inspect.ico'

# Point an existing command at a new executable and preserve the selected-file argument.
Set-WcmItemProperty -Target File -LiteralKeyPath 'Tools\Inspect' -Command '"C:\Program Files\DevTools\inspector.exe" "%1"'

# Make the root group available without Shift and request bottom placement.
Set-WcmItemProperty -Target File -LiteralKeyPath Tools -Extended:$false -Position Bottom

# Update one metadata key, then remove that key.
Set-WcmItemProperty -Target File -LiteralKeyPath 'Tools\Inspect' -Metadata @{ Category = 'Diagnostics' }
Set-WcmItemProperty -Target File -LiteralKeyPath 'Tools\Inspect' -RemoveMetadataKey Category

# Preview a new icon on the current user's file commands tagged for DevTools.
Get-WcmChildItem -Target File -Scope CurrentUser -Recurse
    | Where-Object { $_.Type -eq 'Command' -and $_.Metadata['Project'] -eq 'DevTools' }
    | Set-WcmItemProperty -IconPath 'C:\Icons\devtools.ico' -WhatIf
```

`-Name` changes the visible text. Use `Move-WcmItem` to rename the key or move an item to another parent or Explorer target. The setter edits command text only on commands and permits `-Extended` and `-Position` only on root items.

## Findings in repair order

### 1. Restore a complete import

In the creation function, the named `process { }` block ends on line 36. Executable statements begin outside it on line 38. PowerShell 7 reports `MissingNamedBlocks`. The ternary expression on line 68 also fails in 5.1. In the read functions, 5.1 rejects the leading pipeline operators in `Get-WindowsContextMenuItem` and the explicit generic method call `[array]::Empty[PSCustomObject]()` in the child enumerator. Fixing the ternary alone leaves both hosts impaired. Limit the loader to the intended script directories, make any required-file failure terminate import, and assert the exact exported set in a fresh process. [Creation](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/New-WindowsContextMenuItem.ps1) · [Item reader](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Get-WindowsContextMenuItem.ps1) · [Child enumerator](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Get-WindowsContextMenuChildItem.ps1)

### 2. Make registry scope and deletion explicit

Every operation currently targets `HKEY_CLASSES_ROOT`. Windows merges per-user and machine registrations there. New keys written through that view generally go to the machine classes store, while a value write can go to an existing per-user key. A readable entry therefore says little about where an edit will land or whether it will succeed. Use effective reads for discovery, default new writes to `HKCU\Software\Classes`, and make machine writes explicit. When editing an existing item, resolve it in the chosen physical store and report that path. If it exists only in another store, tell the caller where it was found. [Base path](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Private/Get-WindowsContextMenuTypeRegistryPath.ps1) · [Microsoft's HKCR read and write rules](https://learn.microsoft.com/en-us/windows/win32/sysinfo/hkey-classes-root-key)

Removal tests for a command first and recursively deletes the whole key on success. A registration that also has group children therefore bypasses the `-Recurse` check. For a group, the code checks the count returned by the public enumerator. Unrecognized or unreadable child keys can yield zero visible children even though data exists. The reader's `ChildCount` uses the raw `Shell` subkey count, so even the module's own two counts can disagree. Make a complete read of the physical subtree a prerequisite to deletion, allow for expected structural keys such as a command's `Command`, and refuse ambiguous or unreadable structures. Use `ShouldProcess` on every public mutation and put the decision before the first write. [Removal branches](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Remove-WindowsContextMenuItem.ps1) · [Enumeration filter](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Get-WindowsContextMenuChildItem.ps1) · [PowerShell ShouldProcess](https://learn.microsoft.com/en-us/powershell/scripting/learn/deep-dives/everything-about-shouldprocess)

### 3. Give paths and item inspection a single meaning

The converter interleaves path construction, existence checking and classification. Omitting `-LiteralKeyPath` returns a root, while binding `''` fails parameter validation. Creation passes its default empty parent explicitly. Repeated separators and mixed leading or trailing separators can also produce unintended segments. Validate a new `-Key` as one literal segment, normalize logical paths once, and use a separate internal operation to resolve an existing parent group. Keep the `*` file class literal. Report the failing element of a batch.

Reading one item calls the converter and then repeats the lookup through both predicates. Enumeration repeats those reads for each child and suppresses errors with `Ignore`. A failed resolution can even leave the enumerator constructing a `\Shell` path from an empty result. Inspect the opened key once, release owned registry handles promptly, and reuse its classification. Distinguish missing, inaccessible, unsupported and ambiguous results. Define whether a public read continues with later inputs after an individual error and honor `-ErrorAction Stop`. Preserve raw label/resource data and command strings where present. Use the label field appropriate to each supported layout. [Converter](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/ConvertTo-WindowsContextMenuRegistryPath.ps1) · [Reader](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Get-WindowsContextMenuItem.ps1) · [Shell display-name rules](https://learn.microsoft.com/en-us/windows/win32/shell/context-menu-handlers)

### 4. Finish the write lifecycle

| Operation | Failure or gap in the current source | Required behavior |
| --- | --- | --- |
| Create | Accepts a recognized command as a parent, permits a command item without command text, suppresses the initial provider error, and matches an English duplicate-key message. Subsequent independent writes can leave a partial item. | Validate the entire request first. Use a typed collision/error outcome, stop on a failed write, and clean up only data created by that attempt. Read the stored result back from the same scope. |
| Edit | The exported setter accepts no declared inputs and performs no work. | Dispatch by item kind, distinguish omitted values from explicit clearing, preserve unrelated values and their registry types, and make repeat updates predictable. |
| Copy and move | An ordinary item fails the copy guard. A new destination fails the existing-item resolver. Provider recursion alone leaves the destination layout, collisions and return value unspecified. Move has no implementation. | Treat the destination as the final logical key, validate its parent, reject a collision or a destination inside the source, and preserve supported menu data and its registry types. Refuse transfers that would include unrelated data. Verify the destination before a move removes the source. |
| Icons and command text | The icon helper checks `.ico` case-sensitively, uses wildcard-aware path commands and prints `$actualIconPath` before assigning it. The writers lack a verified contract for indexed resource icons, quoted arguments and unexpanded strings. | Resolve literal file paths only when appropriate, preserve resource references, and report the supplied value in warnings. Round-trip a path with spaces, a quoted Shell placeholder, an icon resource and an absent optional icon. |

The implementation must also account for an item changing between validation and mutation. A collision, failed copy or failed source removal should leave the caller able to identify exactly which source and destination still exist. Quiet success after a partial operation is particularly harmful in scripts that retry. [Creation flow](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/New-WindowsContextMenuItem.ps1) · [Copy implementation](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Public/Copy-WindowsContextMenuItem.ps1) · [Icon handling](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Private/Set-WindowsContextMenuIconProperty.ps1)

### 5. Resolve distribution and support gaps

- **RegJump is a distribution blocker.** The checkout includes a 365,968-byte `regjump.exe` whose product version is 1.11. The wrapper invokes that fixed path. The included EULA restricts publication for copying, and Microsoft's licensing FAQ explicitly addresses bundling utilities with other software. Remove the binary from the distributable source tree and package, and make navigation use an optional, separately installed tool. A missing helper should affect only the navigation command. [Wrapper](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Private/Invoke-RegJump.ps1) · [Included EULA](https://github.com/ElianFabian/PsWindowsContextMenuManager/blob/bbd8be9423301edd07e43c6072e625693fe48788/PsWindowsContextMenuManager/Private/regjump/Eula.txt) · [Sysinternals licensing FAQ](https://learn.microsoft.com/en-us/sysinternals/license-faq) · [Official RegJump download](https://learn.microsoft.com/en-us/sysinternals/downloads/regjump)
- **Users lack an installation and compatibility contract.** The audited tree has no module manifest, README, project license, public command help, release notes, test suite or CI workflow. Choose the project license with the owner. Add a versioned manifest, explicit exports, Windows/PowerShell requirements, install and uninstall instructions, examples and a tested package. Removing a module's files and removing registrations it created are separate user operations and should each have instructions.
- **The refactor affects existing scripts and registrations differently.** The preceding revision used names such as `New-WcmItem`, `Get-WcmItem` and `Resolve-PathKey` and used `-LiteralPathKey` in several commands. The current module exports the long names and uses `-LiteralKeyPath`. Document the mapping and changes in output, path handling and scope. Test an existing classic registration with no module-specific metadata. Decide on aliases from actual compatibility needs.

## Registry registrations and the menu for a selection

Two entries in the same `shell` branch can look alike and have different behavior. A verb can be callable only by software, depend on the selected items or Shift state, or ask a handler to determine its state at runtime. A Shell extension can also contribute entries without a conventional `command` subkey. The Shell combines registrations from several association classes for a given file. A missing command string, a plausible label, or absence from one menu is insufficient to identify an unrelated key. [Static verb visibility and conditions](https://learn.microsoft.com/en-us/windows/win32/shell/context-menu-handlers) · [Shell association arrays](https://learn.microsoft.com/en-us/windows/win32/shell/fa-associationarray) · [Selection-dependent command state](https://learn.microsoft.com/en-us/windows/win32/api/shobjidl_core/nf-shobjidl_core-iexplorercommand-getstate)

The following examples were read from this machine's merged classes view. The paths in the table are relative to `HKEY_CLASSES_ROOT`.

| Key | Evidence found | How the private classifier should treat it |
| --- | --- | --- |
| `*\shell\removeproperties` | `ProgrammaticAccessOnly` and a `DropTarget` child | A registered verb explicitly excluded from the interactive context menu. This explains a real key that a user cannot find by right-clicking. |
| `*\shell\ANotepad++64` | `ExplorerCommandHandler` and no `command` subkey | The application supplies the entry through a handler. Skip it even if Explorer shows it. |
| `*\shell\pintohomefile` | A `command` child with `DelegateExecute`, no command text, and a `CommandStateHandler` on the parent | The current predicate accepts it. The proposed filter excludes delegated invocation from all item operations. |
| `Drive\shell\manage-bde` | Command text, `AppliesTo` and `MultiSelectModel` | Its selection rules fall outside the writer's format. Command text alone would yield a false positive. |

A separate read-only probe called `Shell.Application` → `FolderItem.Verbs()` on this repository's `docs\PROJECT-ASSESSMENT.md`. It returned 15 slots with 14 nonempty labels, including `Edit with &Notepad++`. No verb was invoked. This demonstrates that Windows can supply verbs for a particular file. The label is consistent with the handler registration above, but it does not establish which key produced it or where it appeared on either Windows 11 menu surface. [FolderItem.Verbs](https://learn.microsoft.com/en-us/windows/win32/shell/folderitem-verbs)

To repeat the single-file probe from the repository root, run this in PowerShell on Windows. The labels depend on your installed applications and language.

```powershell
$file = Get-Item -LiteralPath .\docs\PROJECT-ASSESSMENT.md
$shell = New-Object -ComObject Shell.Application
$folder = $shell.NameSpace($file.DirectoryName)
$verbs = $folder.ParseName($file.Name).Verbs()
for ($i = 0; $i -lt $verbs.Count; $i++) {
    $label = $verbs.Item($i).Name
    if (-not [string]::IsNullOrWhiteSpace($label)) { $label }
}
```

### Identifying supported custom items

Begin at the mapped target's `shell` key. A verb is a candidate only as its direct child or as a child of a verified group's local `shell` key. Inspect registry names case-insensitively and read value kinds and contents. These are the proposed contracts for the repaired API.

| Item | Required evidence | Example |
| --- | --- | --- |
| Static command | The verb has an unnamed label and a `command` child with a nonblank unnamed string containing the command line. The key has a single invocation mechanism. | `Get-WcmItem -Target File -LiteralKeyPath 'file_utils\read_content'` returns its stored command text. |
| Local group | The verb has a `MUIVerb` label, a present and empty `SubCommands` marker, and a local `shell` child. Apply the same rules to each child. An empty local group is valid. | `Get-WcmChildItem -Target File -LiteralKeyPath 'file_utils'` lists its supported direct children. |

Allow the writer's optional `Icon` and root-level `Extended` and `Position` values. Exclude verbs with `ProgrammaticAccessOnly`, delegated or handler-based invocation, nonempty command-store lists, external `ExtendedSubCommandsKey` references and mixed layouts. The `shell` and `command` containers themselves are implementation details. An explicit lookup for an unsupported layout reports that outcome, and a failed registry read reports the underlying error. A menu screenshot is unnecessary for this classification.

The saved machine inventory contains 13 registrations with the same simple layout across the audited roots. Each verb has an unnamed label, an `Icon`, and one `command` child with an unnamed command line. All three values are `REG_SZ` and there are no other values or children. Examples include `Directory\shell\git_shell` and `Directory\shell\JetBrains Rider`. Under the format-based contract these are valid results. A script that needs to update only its own definitions should address their exact target, scope and keys. [Registry evidence](EXPLORER-MENU-EVIDENCE.json)

**Write boundary.** Creation accepts a menu command or group at a supported target root or inside a supported menu group. If an unrelated key already occupies the destination, report a collision and leave it intact. For existing items, resolve the exact physical target and verify its supported interactive layout. A matching label, a `command` subkey alone or a caller-supplied result object is insufficient. Before copying, moving or deleting a subtree, account for every affected child and value. If the operation would carry, delete or relocate unrelated or unclassified data, reject it before the first write. `-Recurse` extends removal only to confirmed menu descendants and their implementation data.

For an Explorer compatibility test, register a supported command and group in a disposable profile and check their labels, nesting and Shift behavior. The [machine audit](EXPLORER-MENU-AUDIT.md) records how unrelated entries behaved on one system.

## Path completion and other public API gaps

**Tab should complete the object the parameter accepts.** For `Get-WcmItem -Target File -LiteralKeyPath Tools\Op<Tab>`, suggest matching supported menu children of `Tools`. For `New-WcmItem -ParentLiteralKeyPath`, suggest only supported groups. In copy and move destinations, complete existing group prefixes in the destination target and scope, and let the caller type a new leaf. Display labels and item kinds in tooltips, but insert the logical key. An in-memory `Register-ArgumentCompleter` probe on both Windows PowerShell 5.1 and PowerShell 7 returned the properly quoted `'Tools\Open Notes'` for `Tools\Op` with the original target parameter (`-Type File`) bound. The module still needs the registry-backed implementation. [PowerShell argument completion](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/register-argumentcompleter)

| Existing API reviewed | Recommendation for this library |
| --- | --- |
| PowerShell FileSystem and Registry providers expose item operations. The Registry provider models values as properties of keys. | Keep item creation, inspection, enumeration, transfer and removal. Let the typed setter clear individual properties. Keep registry reads and writes behind the menu-item API. [FileSystem provider](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_filesystem_provider) · [Registry provider](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_registry_provider) |
| Windows provides `RegRenameKey` and `RegCopyTree`. | Support a same-parent key rename through `Move-WcmItem`. Evaluate native rename internally so a simple rename need not copy and delete a subtree. A public `Rename-WcmItem -NewKey` is a convenience candidate once there is evidence of demand. [RegRenameKey](https://learn.microsoft.com/en-us/windows/win32/api/winreg/nf-winreg-regrenamekey) · [RegCopyTree](https://learn.microsoft.com/en-us/windows/win32/api/winreg/nf-winreg-regcopytreew) |
| The Shell looks up verbs across the file's association array, which may include its ProgID, extension-specific `SystemFileAssociations` and the all-files class. | Prioritize extension-specific targeting after the four existing targets work. For example, a user should be able to add a verb just for `.md` files. Keep this independent of changing the user's default application. [Association arrays](https://learn.microsoft.com/en-us/windows/win32/shell/fa-associationarray) |

One further improvement worth shipping early is **passing a read result to a mutation**. For example, `Get-WcmItem … -Scope CurrentUser | Remove-WcmItem -WhatIf` should preview the exact physical item read. Bind its key path, target and scope together. An object from a merged lookup with ambiguous provenance must require a physical scope before it can feed a write.

## Repository organization from the author's PowerShell modules

The local PowerAdb checkout has additional work in progress. Its loader, manifest, argument completer, content-row implementation and release workflow matched the public revision `8dbd31f` when compared as text with normalized line endings. PSGoogleTranslate and PsAndroidResource provide smaller examples of the same author's module layout.

| Source pattern | Application to this module |
| --- | --- |
| PowerAdb keeps individually editable functions in `Public/` and `Private/`, checks whether public filenames match their functions, and registers completers separately. Its manifest allows wildcard function exports and its source loader can continue after an import error. [Loader](https://github.com/ElianFabian/PowerAdb/blob/8dbd31f69c2da2051274a539bffd36157c5f24f1/PowerAdb.psm1) · [Manifest](https://github.com/ElianFabian/PowerAdb/blob/8dbd31f69c2da2051274a539bffd36157c5f24f1/PowerAdb.psd1) | Keep the existing installable module directory and one public command per file. Declare the 13 exports in the manifest, check them against the loaded functions, and make a required script failure terminate import. The existing recursive loader would also discover unrelated scripts placed under the module. |
| PowerAdb gives each `Adb.ContentRow` a PowerShell type name and selects default display properties while retaining access to its full data. [Content-row implementation](https://github.com/ElianFabian/PowerAdb/blob/8dbd31f69c2da2051274a539bffd36157c5f24f1/Public/Get-AdbContentEntry.ps1) | Construct every `Wcm.MenuItem` in one private function. Show `Target`, `Type`, `KeyPath` and `Name` by default. Keep `Scope`, `RegistryPath`, `IsExtended`, `Metadata` and kind-specific properties available to pipelines and `Select-Object`. Register the display settings once when the module loads. |
| PsAndroidResource uses the same private path resolver for a public command and for a completer that reads previously bound parameters. PowerAdb shares a path completion script block across several parameter names. [Resource command](https://github.com/ElianFabian/PsAndroidResource/blob/ce09ebe7cdbb9c61c6b53103986a376b220c10c0/Public/Get-AndroidResourceValue.ps1) · [Resource completer](https://github.com/ElianFabian/PsAndroidResource/blob/ce09ebe7cdbb9c61c6b53103986a376b220c10c0/ArgumentCompleter.ps1) · [PowerAdb completer](https://github.com/ElianFabian/PowerAdb/blob/8dbd31f69c2da2051274a539bffd36157c5f24f1/ArgumentCompleter.ps1) | Register logical-path completions in one file. Listing and completion should call the same private child lookup with the same target, scope and layout checks. Parent parameters suggest groups. A destination override must change which branch completion reads. |
| PSGoogleTranslate's README shows an invocation next to its output, explains discovery and lists the fields returned to callers. [Usage examples](https://github.com/ElianFabian/PSGoogleTranslate/blob/e49d0756fedb66d2df2e14829181242d85dcc254/README.md) | Open the README with a working group and command, show the resulting item, then filter it by metadata and preview its cleanup. Keep the compatibility matrix, registry audit and development plan in `docs/`. |
| PowerAdb checks the tag against the manifest version, builds a ZIP, imports the extracted artifact on each test host and attaches the tested ZIP to a GitHub release draft. [Release workflow](https://github.com/ElianFabian/PowerAdb/blob/8dbd31f69c2da2051274a539bffd36157c5f24f1/.github/workflows/release.yml) | Stage just the installable module and test that artifact on Windows PowerShell 5.1 and PowerShell 7 on Windows. The source loader suffices for 13 commands. Consider bundling or precompilation only if a measured import cost warrants it. |

## What constitutes a complete first release

A standard Windows user can install the declared package, create a group with a command, inspect and edit it, copy and move it, preview its removal, and clean it up. Each operation names the intended registry scope, preserves unrelated data and reports failures accurately. The same package passes its declared PowerShell matrix. An interactive Explorer check confirms the label, placement, submenu, target argument and removal on the Windows builds advertised. A maintainer can reproduce those checks from a fresh checkout. The [step-by-step plan](COMPLETION-PLAN.md) turns these conditions into individual acceptance tests.

Include the supported-format filter and logical-path completion in the first release. File-extension or ProgID targeting and import/export of compatible menu definitions are possible follow-ups.
