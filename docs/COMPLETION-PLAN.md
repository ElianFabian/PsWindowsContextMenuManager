# Step-by-step completion plan

> Historical plan written before release 0.1.0. The original 13-command implementation described here shipped in 0.1.0; the current public API also includes `New-WcmCondition` and subsequent 0.2.0 additions. Use the [Usage Guide](USAGE-GUIDE.md) and [0.2.0 release notes](RELEASE_NOTES_0.2.0.md) for the current API.

**Implementation update at the time of this plan.** The working tree implemented the 13 public commands, argument completion, persisted metadata and per-item transacted writes. The [package tests](../tests/Invoke-Tests.ps1) exercise the extracted module against isolated registry fixtures in Windows PowerShell 5.1 and PowerShell 7. Interactive Explorer validation and release publication were separate steps.

Start from `bbd8be9`. The [project assessment](PROJECT-ASSESSMENT.md) records the baseline for the 13 existing public command files. The first release repairs those operations and adds logical-path completion for static commands and local groups. A single private registry classifier establishes eligibility. Explorer checks validate how these custom items behave.

## 1. Capture the failing baseline

From the repository root, start separate `powershell.exe -NoProfile` and `pwsh -NoProfile` sessions. In each, run the following read-only checks. Keep the host version, parser diagnostics and missing exports together. An import that produces a module object can still be incomplete.

```powershell
$PSVersionTable.PSVersion
$moduleDir = Get-Item -LiteralPath .\PSWindowsContextMenuManager
$files = Get-ChildItem -LiteralPath $moduleDir.FullName -Recurse -File |
    Where-Object Extension -in '.ps1', '.psm1'
foreach ($file in $files) {
    $tokens = $null
    $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile(
        $file.FullName, [ref]$tokens, [ref]$errors
    )
    foreach ($errorRecord in $errors) {
        '{0}:{1} {2}' -f $file.Name, $errorRecord.Extent.StartLineNumber, $errorRecord.ErrorId
    }
}

$modulePath = Join-Path $moduleDir.FullName 'PSWindowsContextMenuManager.psm1'
$module = Import-Module $modulePath -PassThru
$publicDir = Join-Path $moduleDir.FullName 'Public'
$expected = (Get-ChildItem -LiteralPath $publicDir -Filter '*.ps1' -File).BaseName
$actual = @($module.ExportedFunctions.Keys)
Compare-Object -ReferenceObject $expected -DifferenceObject $actual
```

**Baseline result.** On PowerShell 7.6.9 the missing export is `New-WindowsContextMenuItem`. On Windows PowerShell 5.1.26100.9818 the two `Get` commands are also missing. The final regression test should compare against the agreed public names in the assessment so that deleting a public file cannot accidentally make the test pass.

## 2. Agree on the public behavior before changing registry code

The [proposed public API](PROJECT-ASSESSMENT.md#proposed-public-api) defines the 13 commands, their parameters and their results. Use the following defaults to design and verify that contract. The repository has no declared support matrix or versioned API contract.

| Decision | Proposed first-release behavior |
| --- | --- |
| Public names | Use `Wcm` as the proposed noun prefix, retaining `PSWindowsContextMenuManager` as the module name. For example, `Get-WindowsContextMenuItem` becomes `Get-WcmItem`. Record any migration aliases separately from function exports. Long names in the baseline refer to the current source. |
| Hosts and Windows versions | Target x64 Windows PowerShell 5.1 and current supported PowerShell 7 on Windows. Set a precise minimum 7.x version if compatibility varies within that family. List the Windows builds used for registry and Explorer validation. |
| Read and write scope | Keep the effective merged view for discovery. Use the current user's physical classes store for writes by default. Allow an explicit machine scope. Include the resolved path and scope in results and errors. A write to an item visible only in another store must explain the mismatch. |
| Targets and existing keys | Keep `File`, `Directory`, `Desktop` and `Drive` and their historical mappings. Document `Desktop` as folder background. Reserve distinct names if adding desktop-only selection or an alias for directory background. Accept existing static commands and local nested groups that match the writer's format, including entries created with the companion scripts. |
| Paths and input | Accept slash and backslash for logical paths. Return a consistent backslash form. Use an omitted path for a listing root. Require exactly one nonempty key segment at creation. Define a single-segment path's parent as the logical root. |
| Reading and enumeration | Emit a `Wcm.MenuItem` snapshot with `Target` for the Explorer context and `Type` for `Command` or `Group`. Keep the command-string and group-count fields. Requesting children of a command returns that command once for compatibility. A group request lists direct children. `-Depth 1` adds one further level, and an explicitly supplied depth caps recursion even with `-Recurse`. |
| Optional metadata | Accept a string-to-string dictionary on create and edit. Store it on each supported item, merge supplied keys on edit and remove individual keys explicitly. Existing items start with an empty dictionary. |
| Batches and errors | Preserve input order for arrays and piped strings. Test commands return false for missing or nonmatching items. Report a read failure distinctly from absence. Reads identify the failing element and honor `-ErrorAction`. Every mutation rejects an unsupported or ambiguous target, including direct paths and pipeline input. |
| Mutations and output | `New`, `Set`, `Copy` and `Move` return the resulting item from its physical destination. Successful removal is quiet. All five honor `-WhatIf` and `-Confirm`. Define the copy/move destination as the final logical key, with a collision error by default. |
| Navigation | `Invoke-WcmItem` opens Registry Editor at a resolved key. Document the historical command name and give the navigation operation an explicit help example. Accept a separately installed RegJump. |

**Acceptance.** A maintainer can predict the result of reading a leaf, enumerating a group, addressing a missing destination, editing a machine-only entry from user scope, and passing an array with one absent item. The same rules apply to every command that accepts that input.

## 3. Repair loading and establish the test harness

Use the existing module directory as the package root. The [comparison with PowerAdb, PsAndroidResource and PSGoogleTranslate](PROJECT-ASSESSMENT.md#repository-organization-from-the-authors-powershell-modules) explains the layout choices. This is the proposed layout after the corresponding implementation steps.

```text
PSWindowsContextMenuManager/
  PSWindowsContextMenuManager.psd1    # Version, supported hosts and 13 public commands
  PSWindowsContextMenuManager.psm1    # Load runtime scripts and register completion
  ArgumentCompleter.ps1              # Shared logical-path parameter registrations
  Public/                            # One file per exported Wcm command
  Private/                           # Registry resolution, classification, item construction and writes
tests/                               # Public contract, registry fixtures and completion tests
  fixtures/                          # Small known layouts and expected results
docs/                                # Design, implementation plan and Explorer evidence
.github/workflows/                   # Windows checks and release artifact validation
README.md                            # Installation and a working example with output
```

1. Put the complete creation body inside a valid function body. Replace the ternary expression, leading pipes and explicitly typed generic empty-array call with syntax supported by the selected minimum hosts.
2. Limit dot-sourcing to the intended public and private scripts. Make the first failed required script terminate import with its filename. Export the agreed public names explicitly and keep the recursive enumeration helper private.
3. Add a module manifest (`.psd1`) with an owner-selected version, stable GUID, root module, minimum PowerShell version, compatible editions and explicit exports. Add a clear Windows/Registry-provider check. Verify module import by path and by installed name.
4. Add Pester tests for parsing and importing in fresh processes. Build a registry fixture under a unique `HKCU\Software` test subkey outside `Software\Classes`. Redirect the private class-root lookup to that fixture for integration tests. Keep real Registry-provider semantics for value types, unnamed values, and the literal `*` file class. Use mocks for access failures and interrupted operations that are difficult to cause reliably.
5. In teardown, close open registry handles and remove only the fixture allocated by that test run. Keep an adjacent sentinel key with a known value so unintended changes are observable.

**Acceptance.** Every script parses in each target host. Assert the exact function exports for the milestone, starting with the 13 baseline operations. Assert migration aliases separately. `Get-Command -Module PSWindowsContextMenuManager` exposes no private helpers, and a deliberately broken test copy fails import. The fixture suite runs twice and preserves its sentinel. At this stage some command behavior tests should still fail.

## 4. Implement path resolution, classification and enumeration

1. In the type mapper and converter, separate construction of a physical path from requiring an existing item. Support an absent leaf for creation and transfer. Resolve a group parent independently and enforce the chosen scope. Lazily create necessary current-user class containers only as part of an approved mutation.
2. Implement `Split-WindowsContextMenuKeyPath` using the same segment rules. Define `-Parent` as the default, support `-Leaf`, and reject both switches together. Cover top-level, nested, mixed-separator, malformed and whitespace-only inputs. Preserve ordinary spaces, Unicode and literal brackets in valid names.
3. Build one private inspection routine that can identify a supported command, a local group, an unsupported layout or a mixed layout. Check both the structural keys and the values they contain. Surface unreadable and missing keys distinctly. Release handles after use.
4. Rework `Get` and all three `Test` commands around that routine. Use each current input element. Define `ChildCount` as the number of supported direct menu children returned by the same enumeration. Keep the physical count private for mutation checks. Read supported values in their original registry types for transfer.
5. In `Get-WindowsContextMenuChildItem`, decide leaf/group behavior per input and stream a group before its descendants. Stop before accessing children if the parent resolution failed. Keep unsupported children out of ordinary menu output while ensuring their presence is visible to the mutation checks.
6. Use one object constructor for `Get`, enumeration and successful mutations. Test the PowerShell type name, the independent `Target` and `Type` properties, the physical or effective scope in the result, the root parent path and kind-specific properties. For a Shift-only root group, verify that a child reports the same target and its own Shift marker. Verify that a legacy item has an empty metadata dictionary.

Use a fixture with `Tools\Inspect`, `Tools\More\Details`, an empty group, a missing path and an unsupported sibling. Test a separate ambiguous item. Vary the physical order of siblings so tests assert parent-before-descendant order without depending on provider sorting.

**Acceptance.** Batch and pipeline tests both return `True, False` for the known/missing pair. Separate and batched child requests obey the same leaf and missing-item rules. Listing `Tools` at depth 0 yields `Inspect` and `More`. Depth 1 also yields `Details` once. Root discovery can see a machine registration while a current-user lookup of that same key reports absence in the user store.

### Recognize the two supported formats

1. Use the same classifier for lookup, predicates, listing, completion and mutation targets. Check the target root or enclosing local group, then check the verb's required names, value kinds and contents against the [command and group layouts](PROJECT-ASSESSMENT.md#identifying-supported-custom-items). Accept the writer's optional icon and root-level Shift flag and position. Verify an existing registration can qualify without an ownership marker.
2. Use real examples from the [Explorer audit](EXPLORER-MENU-AUDIT.md) to test look-alikes. Include a plain metadata key, a command with `ProgrammaticAccessOnly`, a `command` child containing both command text and `DelegateExecute`, a verb with `ExplorerCommandHandler`, a nonempty `SubCommands` list, a cascade referencing `ExtendedSubCommandsKey`, and a key that matches both command and group checks. Assert each is excluded from listing, counts and completion. Membership tests return false and direct mutations fail before making any change. An unreadable key produces a read error.
3. Put a supported command beside an unsupported child inside a local group. Listing the group must still return the supported child. Copying, moving or recursively deleting the whole group must refuse the operation and preserve both children. Repeat with an unexpected value on the verb itself.
4. Include a layout copied from the audited Git Bash or JetBrains Rider registration as a positive fixture. Both applications use the same static command format as the writers. Also seed a case where discovery and the physical write scope differ. Verify that every mutation reopens and classifies its target in the intended physical store. Run these checks in isolated fixtures before exercising mutations on real Explorer registrations.

### Complete logical paths with Tab

1. Register one shared parameter completer for the relevant commands when the module loads. Read the bound source or destination target and scope. For a destination, inherit the source settings unless explicitly overridden. If the target is still unbound, offer deduplicated immediate matches with target names in the tooltip. Read only the current prefix's parent in the relevant roots.
2. For logical item inputs, suggest only supported context-menu items. For `-ParentLiteralKeyPath` and destination prefixes, suggest supported groups and insert a trailing separator where the caller will continue typing. Let callers type a new leaf. Recheck the physical destination for collisions, including keys intentionally omitted from completion. Logical-key completion uses the private classifier and never loads Shell handlers.
3. Return a `CompletionResult` for each match. Quote insertions for spaces and apostrophes, preserve literal brackets and Unicode, handle both separator forms and compare prefixes case-insensitively. Reflect a create, rename or removal on the next completion. Missing or inaccessible parents should finish quietly.
4. Drive tests through `TabExpansion2` on both PowerShell editions. Check actual insertion text for `Tools\Op`, a quoted partial path, a group-only parent, cross-scope destinations and equal names under different targets. Parse or bind the completed line to verify it passes the literal key as one argument. Use a provider-call counter to ensure a keystroke enumerates only the relevant parent.

## 5. Deliver create, edit and safe removal

1. Validate names, target, scope, parent kind and item kind before allocating a key. Require command text for commands. Reject command-only fields on groups and root-only properties on children. Creating under another command must fail before any key is written.
2. Make creation refuse an existing destination using stable provider or registry error information. Eliminate matching against localized error text. Treat dependent write failures as terminating for that item. If the operation created keys before failing, clean up only those it can identify as its own.
3. Write the unnamed label and command values, `MUIVerb`, empty cascade marker, `Icon`, `Extended` and `Position` with intentional registry types. Store command text as supplied, including quotations and Explorer placeholders. Handle literal icon files and resource specifications independently. Correct the missing-icon diagnostic. Verify raw data through `Microsoft.Win32.RegistryKey` as well as through the public reader.
4. Implement `Set-WindowsContextMenuItemProperty`. Use bound-parameter presence to distinguish an omitted value, an explicit false flag and a request to clear a property. Preserve unrelated values and their types. Test editing a display name and command line together, clearing a root Shift marker, moving a root entry to the bottom of the menu with `-Position Bottom`, and setting an icon on items filtered by metadata with `-WhatIf`. Verify the logical key and target after each edit. Return the reread item. Recover the previous values, or accurately report a partial update, if a later property write fails.
5. Inspect the complete physical target before removal. A plain command with its expected `Command` child and an empty group with its structural `Shell` child should be removable. Require `-Recurse` for a populated supported group. Reject the whole removal if it would delete unrelated, unreadable or unclassified data, including an unexpected value directly on a verb. This applies to commands and groups even with `-Recurse`. Revalidate before removal and use targeted operations that fail if unexpected children appear.
6. Put `ShouldProcess` at the public operation boundary. Give the preview the full physical target and action. Preserve sibling keys in normal operation, on a duplicate, following a denied write, and after a declined confirmation. Recheck assumptions if the target changes during the operation.
7. Support a typed item from `Get-WcmItem` as pipeline input where a mutation accepts an existing item. Test same-named keys in both physical scopes, previewing the user-scoped result and handling an effective result whose source cannot be determined. Confirm the preview identifies exactly one physical target.
8. Round-trip metadata as one optional `PSWindowsContextMenuManager.Metadata` string value holding JSON. Test create, merge, explicit key removal, removing the last key, copy and move. Verify that a child starts with its own dictionary and that a `Where-Object` filter returns only the annotated items. Adding the value to an otherwise unsupported key must never make that key eligible for management. Report malformed metadata before any operation would overwrite or discard it.

**Acceptance.** A standard user can create a top-level group, add and rename a nested command, change its icon, clear the icon, toggle an extended root verb, and remove precisely the requested entries. A duplicate leaves the original intact. A group with one real menu child and one unrelated child lists and counts only the real child. Removing that group with `-Recurse` must fail before removing either child. Also verify that creating a command on top of an excluded key, or creating a child beneath it, leaves its full contents intact. Raw snapshots before and after each `-WhatIf` request match, including when a class container does not exist yet.

## 6. Implement copy and move as one transfer contract

1. Classify the source once and resolve the destination's parent in its Explorer target and physical scope. Support a top-level destination or an existing group. Reject missing parents, command parents, occupied destinations, the source itself and any destination beneath the source. Compare canonical paths with Windows case semantics.
2. Account for the entire affected subtree before writing. Copy or relocate only supported menu items and their implementation data, preserving unnamed values, registry value kinds and unexpanded strings. If the subtree includes an unrelated child or an unclassified value that the transfer would affect, reject the whole operation. Apply the same rule to a same-parent rename. Decide explicitly what happens to root-only properties when moving an item under a group.
3. Copy into the requested final leaf and verify it against the source. Avoid relying on the provider's interpretation of an existing destination container. If writing fails halfway, preserve the source, retain any pre-existing destination data, and remove only this operation's incomplete copy when ownership is clear.
4. For move, remove the source only after verification and a check that it still matches the copied data. If source removal fails, report both physical locations and which copy is complete. A retry must identify the collision safely. Return the destination item only when the requested operation has succeeded.

**Acceptance.** Copy a command and a multi-level group, rename via move, and transfer between `File` and `Directory`. Compare raw source and destination trees, including an unnamed value and an expandable string. Exercise same-key, case-only collision, descendant destination, destination-creation failure, concurrent change, source-removal failure and `-WhatIf`. Include a non-menu descendant and an unknown value on a supported verb. Assert that copy, move and same-parent rename leave the source intact and create no destination in these cases. For every failure, check both ends and the adjacent sentinel.

## 7. Make Registry Editor navigation optional and packageable

1. Remove the bundled Sysinternals executable from the distributable tree and inspect the resulting package contents. Update the wrapper to resolve an explicitly configured or separately installed RegJump executable. Put Microsoft's download and license links in help.
2. Stop before launching anything if key resolution fails. Pass the canonical native registry path as one argument. Give an actionable error for an absent helper and surface a failed native invocation.
3. Test the wrapper with a fake launcher that records arguments. Test an available helper, a missing helper, an invalid item and a path containing spaces. In an interactive test profile, verify that Registry Editor opens at the intended key.

**Acceptance.** Import, enumeration and the entire write lifecycle work on a machine without RegJump. The packaged file inventory excludes the executable. Only the optional navigation command needs that dependency. [Sysinternals licensing FAQ](https://learn.microsoft.com/en-us/sysinternals/license-faq) · [RegJump](https://learn.microsoft.com/en-us/sysinternals/downloads/regjump)

## 8. Validate the package and Explorer end to end

### Verify compatibility with the companion writer

1. Seed an isolated registry fixture using the layouts from the [reference writer](https://github.com/ElianFabian/Windows-ContextMenuManager/blob/9ca523c121bfd2e9d72670699e0ac49ac6359152/Modules/ContextMenuManager.psm1#L24-L86). Model the Shift-only `file_utils` group, its `read_content` command and nested `subutils` group from the [JSON](https://github.com/ElianFabian/Windows-ContextMenuManager/blob/9ca523c121bfd2e9d72670699e0ac49ac6359152/Resource/context-menu-items.json) and [XML](https://github.com/ElianFabian/Windows-ContextMenuManager/blob/9ca523c121bfd2e9d72670699e0ac49ac6359152/Resource/context-menu-items.xml) examples. Inspect stored values directly, including the empty cascade marker.
2. Verify that lookup returns the stored command, group enumeration returns the nested group, and Tab completion inserts the same logical keys. Use a group containing only supported children to verify that copying preserves its root Shift flag.
3. Both original examples include a `nothing` leaf that omits its command. The reference validator checks properties present on each item and permits the omission. The writer passes the missing value to the registry provider. Use the isolated fixture to record the raw result on each supported PowerShell host. A missing or blank command line falls outside the proposed executable-command format. In that case, verify that lookup still finds `read_content` and that a transfer or recursive removal of the full group preserves the complete tree. [Reference validator](https://github.com/ElianFabian/Windows-ContextMenuManager/blob/9ca523c121bfd2e9d72670699e0ac49ac6359152/Modules/ErrorFunctions.psm1#L65-L125)
4. In a disposable Explorer profile, use a harmless command to check the group on a file's classic menu with Shift held. Confirm its label, nesting and command argument. A regular right-click can omit the group while the registry-backed API still returns it.

**Acceptance.** The installed module can read and manage the seeded executable command by logical path. It can enumerate the legacy group and offer its supported children through completion. These operations require neither the original JSON/XML file nor a query against a running Explorer window.

### Verify the release artifact

Build the candidate once from the module directory. If releasing a ZIP, extract that same ZIP into a clean module search path for both Windows hosts and compare the actual exports with the 13-name public contract. Check the package inventory for required runtime scripts and for accidental inclusions such as tests, audit evidence or the bundled RegJump executable. For a tagged release, verify that the tag and manifest versions agree.

| Layer | What to run | Evidence to retain |
| --- | --- | --- |
| PowerShell contract | In Windows CI, run parser and manifest validation, PSScriptAnalyzer, and the Pester suite in separate 5.1 and 7 processes for the declared matrix. Pin test-tool versions compatible with those hosts. | Host, architecture, tool versions, exact exports, test counts and failure diagnostics. |
| Registry provider | Run the isolated fixtures for all four targets, root/nested items, permissions, duplicates, unknown children, interrupted mutations and mixed arrays. Test default values, empty markers and registry value kinds independently of the object returned by the module. | Before/after assertions, cleanup result and unchanged sibling data. |
| Installed package | Install the built artifact in a fresh Windows user profile, import by name, run the public create/read/edit/copy/move/remove lifecycle, then uninstall. Repeat the exercise with a pre-existing, manually seeded classic verb. | Artifact version, file list, successful import and expected residual state after removing the sample registrations. |
| Physical scope | In a disposable Windows environment, create the same key name in per-user and machine classes with distinguishable labels. Exercise effective reads and explicitly scoped mutations. Run ordinary user checks without elevation and machine-scope checks with the appropriate rights. | Actual hive changed, expected error on denied writes, and the untouched counterpart in the other hive. |
| Explorer | In a disposable desktop profile, register a harmless sample command and nested group. Right-click a file, folder, empty folder background, desktop background and drive. Check the classic menu on Windows 11, ordinary/Shift visibility, submenu labels, icon and position. Invoke the sample on a path with spaces and inspect its captured argument. Edit and remove it, then reopen the menu. | Windows build, tested surface, visible location, received argument, refresh behavior and disappearance after cleanup. |

Ship only host/build combinations covered by the stated support policy. If Explorer lags behind a successful write, investigate a Shell change notification and retest before documenting a restart requirement. [Microsoft's guidance on association changes](https://learn.microsoft.com/en-us/windows/win32/shell/fa-file-types)

## 9. Document and cut the first release

1. Write the English README around one working lifecycle with copyable commands and explicit cleanup. Include installation, required Windows/PowerShell versions, privilege boundaries and the classic-menu location. Explain what happens to existing verbs when the module itself is uninstalled.
2. Add `Get-Help` examples and parameter/output documentation for every shipped command. Include a quoted file argument, a nested group, `-Depth`, `-WhatIf`, transfer collision, optional Registry Editor navigation, path completion and a Shift-only menu item. Explain how the supported command and group layouts determine which existing items appear in lookup and completion. Use actual package behavior for every example.
3. Add migration notes for the existing long commands and pre-refactor scripts. For creation, map the previous `-Type` to `-Target` and `-ItemType` to `-Type`. Cover object-property filters in the migration examples. Explain the effective-read/per-user-write defaults, the `Desktop` mapping and any object or enumeration changes. Obtain the maintainer's choice of project license, version and distribution channel.
4. Validate the manifest and package inventory, install the exact candidate artifact used for tests, then record the tested commit, version, host/build matrix and known limitations in release notes. Tag or publish through the selected channel when the maintainer chooses to release.

**Completion check.** A new user can follow the README from installation to cleanup and complete a menu path with Tab. A maintainer can reproduce tests proving that a look-alike key cannot be added to, adopted, copied, moved or deleted through the public commands. Every shipped command has observable, documented behavior in the installed artifact. Each registry mutation has a tested preview and failure case.
