# Which registered verbs appeared in Explorer?

Windows 11 26H2, build 26300.9974, 10 December 2026. **49 immediate verb keys** were inspected across five roots. **25** key names matched a canonical verb in the ordinary classic menu, **6 more** matched only when extended verbs were requested, and **18** did not match in either query for these selections. The desktop PowerShell 7 match has two possible source keys. These are counts of registrations across contexts, so the same verb can count once per context.

The [evidence snapshot](EXPLORER-MENU-EVIDENCE.json) contains the raw registry inventory, the complete returned classic menu rows, the transcribed primary menus, and the per-key matches. Original localized labels, accelerator markers, unnamed values, registry types, commands, handler identifiers and full condition expressions are preserved. An empty string as a JSON property name denotes the unnamed registry value.

## Results by context

| Target | Direct keys | Ordinary classic | Extended only | No classic match | Primary menu evidence |
| --- | ---: | ---: | ---: | ---: | --- |
| Desktop background | 6 | 3 | 0 | 3 | Classic query only |
| File | 6 | 4 | 0 | 2 | Main and App extensions |
| Folder | 13 | 8 | 2 | 3 | Main and App extensions |
| Drive | 15 | 4 | 2 | 9 | Main (no App extensions row) |
| Folder background | 9 | 6 | 2 | 1 | Main and App extensions |

The queries used the repository’s `.gitattributes` file, its `docs` folder, the background of the repository folder, the `C:\` drive selected under This PC, and the virtual Shell desktop background. These distinguish a folder object from the empty space inside it. The drive details pane reported BitLocker **Off**. The drive’s pin action also depends on the current user’s state.

## Which properties distinguished the results?

- **The strongest exclusion here was `ProgrammaticAccessOnly`.** The `removeproperties` verb had this marker and a registered drop target, and it appeared on neither tested file menu. Windows explicitly documents this marker as reserving a verb for programmatic use. [Windows Shell visibility rules](https://learn.microsoft.com/en-us/windows/win32/shell/context-menu-handlers)
- **`Extended` narrowed the search but did not guarantee appearance.** All six extended-only matches had it. Three further keys named `cmd` also had it and remained absent. All three carried `HideBasedOnVelocityId`. The three `Powershell` keys with `ShowBasedOnVelocityId` and the three `WSL` keys appeared in extended mode. The comparison establishes a pattern on this build. It does not isolate a causal effect for the feature IDs.
- **`AppliesTo` selects between real commands.** Both drive keys for “Turn on BitLocker” have the same localized label. Their expressions require different values of `System.Volume.BitLockerRequiresAdmin`. The classic query returned `encrypt-bde-elev`. Explorer displayed the same label in its primary menu, where the UI alone could not distinguish the two keys. Nine of ten keys with `AppliesTo` were absent for these selections. [Windows Shell selection conditions](https://learn.microsoft.com/en-us/windows/win32/shell/context-menu-handlers)
- **A `command` child is a poor membership test.** Of 38 registrations with that child, 20 matched ordinary and six matched extended-only. Twelve had no match. Conversely, Notepad++ and four PowerShell 7 cascade registrations matched without that child. The module’s current command/group predicates would accept 38 of the 49 shapes and miss these five observed matches. These counts measure agreement with this selection-specific classic query, not permanent false positives or negatives.
- **Handlers and cascades need selection evidence.** `ExplorerCommandHandler` occurred on the visible Notepad++ command and on three desktop keys without a canonical match. `ExtendedSubCommandsKey` occurred on four visible PowerShell 7 entries and two unobserved File ownership entries. A group can use an external definition. A label, icon, or handler GUID alone cannot identify its visible state.
- **Placement matters.** The file’s primary menu put Add to Favorites on the main surface and Edit with Notepad++ under App extensions. Git Bash appeared in the ordinary classic folder menu and was absent from both observed primary folder surfaces. This build showed **Customize menu**. Microsoft documents that users can configure extension placement. [Windows 11 context-menu customization](https://blogs.windows.com/windows-insider/2026/08/17/improving-file-explorer-context-menu-faster-simpler-and-more-customizable/)

## Every direct registration

**Ordinary** and **Extended only** indicate an exact case-insensitive match between the key name and the canonical verb returned by the classic Shell query. **No match** means neither query returned that identifier. A handler can omit or change its canonical verb, and another selection or configuration may give different results. A matching identifier is stronger than matching translated text, but cannot always establish which physical registry key supplied an entry. [Shell canonical verbs](https://learn.microsoft.com/en-us/windows/win32/shell/how-to-implement-the-icontextmenu-interface)

The **Primary** column records visual label matches. **Unseen** covers the main menu and its App extensions list where present. Other flyouts such as Open with were outside that comparison. **Unverified** marks a surface without a visual capture.

### Desktop background

`HKEY_CLASSES_ROOT\DesktopBackground\shell`

| Registry key | Classic | Primary | Classic label or registry evidence |
| --- | --- | --- | --- |
| `.SpotlightLearnMore` | No match | Unverified | ExplorerCommandHandler and CommandStateSync. Handler-dependent. No matching verb was returned. |
| `.SpotlightNextImage` | No match | Unverified | ExplorerCommandHandler and CommandStateSync. Handler-dependent. No matching verb was returned. |
| `Display` | Ordinary | Unverified | **Display settings**. Settings URI and a command child with DelegateExecute. |
| `EditStickers` | No match | Unverified | ExplorerCommandHandler and CommandStateSync. The handler’s reason for absence was not established. |
| `Personalize` | Ordinary | Unverified | **Personalize**. Settings URI and DelegateExecute. HideInSafeMode is present. |
| `PowerShell7x64` | Ordinary | Unverified | **PowerShell 7**. References the shared PowerShell 7 cascade via ExtendedSubCommandsKey. The desktop also inherits this verb name from Directory\Background. The supplying key is ambiguous. |

### File

`HKEY_CLASSES_ROOT\*\shell`

| Registry key | Classic | Primary | Classic label or registry evidence |
| --- | --- | --- | --- |
| `afirma.sign` | Ordinary | Unseen | **Firmar con Autofirma**. Plain command text and icon. |
| `ANotepad++64` | Ordinary | App extensions | **Edit with Notepad++**. ExplorerCommandHandler with no command child. The Shell supplied the application-specific label. |
| `Open with JetBrains Rider` | Ordinary | Unseen | **Edit with JetBrains Rider**. Plain command text and icon. |
| `pintohomefile` | Ordinary | Main | **Add to Favorites**. CommandStateHandler plus DelegateExecute. No default command string. |
| `removeproperties` | No match | Unseen | ProgrammaticAccessOnly is present, with data “Apartment”. Its DropTarget child holds a CLSID. |
| `UpdateEncryptionSettingsWork` | No match | Unseen | AppliesTo and attribute mask/value 8192. File ownership cascade with a Decrypt child. |

### Folder

`HKEY_CLASSES_ROOT\Directory\shell`

| Registry key | Classic | Primary | Classic label or registry evidence |
| --- | --- | --- | --- |
| `AddToPlaylistVLC` | Ordinary | Unseen | **Add to VLC media player's Playlist**. Static command with MultiSelectModel=Player. |
| `AnyCode` | Ordinary | Unseen | **Open with Visual Studio**. Static Visual Studio verb. “Open with Code” in App extensions names a different application. |
| `cmd` | No match | Unseen | Extended together with HideBasedOnVelocityId=6527944. Absent in both queries. |
| `find` | No match | Unseen | LegacyDisable and SuppressionPolicy=128 alongside a populated command and DelegateExecute. |
| `git_gui` | Ordinary | Unseen | **Open Git GUI here**. Static Git GUI command with an icon. |
| `git_shell` | Ordinary | Unseen | **Open Git Bash here**. Static Git Bash command with an icon. |
| `JetBrains Rider` | Ordinary | Unseen | **Open Folder as JetBrains Rider Project**. Static folder-project command and icon. |
| `PlayWithVLC` | Ordinary | Unseen | **Play with VLC media player**. Static command with MultiSelectModel=Player. |
| `Powershell` | Extended only | Unseen | **Open PowerShell window here**. Extended together with ShowBasedOnVelocityId=6527944. |
| `PowerShell7x64` | Ordinary | Unseen | **PowerShell 7**. References the shared PowerShell 7 cascade via ExtendedSubCommandsKey. |
| `UpdateEncryptionSettings` | No match | Unseen | AppliesTo and attribute mask/value 8192. File ownership cascade with a Decrypt child. |
| `WizTree` | Ordinary | Unseen | **WizTree**. Static executable command with an icon. |
| `WSL` | Extended only | Unseen | **Open Linux shell here**. Extended. Its command text is present even in ordinary mode when the item is absent. |

### Drive

`HKEY_CLASSES_ROOT\Drive\shell`

| Registry key | Classic | Primary | Classic label or registry evidence |
| --- | --- | --- | --- |
| `change-passphrase` | No match | Unseen | Conditional BitLocker action with AppliesTo and Single selection. |
| `change-pin` | No match | Unseen | Conditional BitLocker action with AppliesTo and Single selection. |
| `cmd` | No match | Unseen | Extended together with HideBasedOnVelocityId=6527944. Absent in both queries. |
| `encrypt-bde` | No match | Main, shared label | Same label as the elevated variant. AppliesTo selects the branch where BitLockerRequiresAdmin is false. |
| `encrypt-bde-elev` | Ordinary | Main, shared label | **Turn on BitLocker**. Same label as its sibling. AppliesTo requires BitLockerRequiresAdmin=true. HasLUAShield is present. |
| `find` | No match | Unseen | LegacyDisable and SuppressionPolicy=128 alongside a populated command and DelegateExecute. |
| `manage-bde` | No match | Unseen | AppliesTo selects active, encrypting or suspended protection. Explorer reported Off on C:. |
| `pintohome` | Ordinary | Main | **Pin to Quick access**. CommandStateHandler and DelegateExecute. The displayed action depends on pin state. |
| `Powershell` | Extended only | Unseen | **Open PowerShell window here**. Extended together with ShowBasedOnVelocityId=6527944. |
| `PowerShell7x64` | Ordinary | Unseen | **PowerShell 7**. References the shared PowerShell 7 cascade via ExtendedSubCommandsKey. |
| `resume-bde` | No match | Unseen | AppliesTo requires suspended protection and the non-elevated branch. |
| `resume-bde-elev` | No match | Unseen | AppliesTo requires suspended protection and the elevated branch. HasLUAShield is present. |
| `unlock-bde` | No match | Unseen | AppliesTo requires a different protection state. DefaultAppliesTo is also present. |
| `WizTree` | Ordinary | Unseen | **WizTree**. Static executable command with an icon. |
| `WSL` | Extended only | Unseen | **Open Linux shell here**. Extended. Its command text is present even in ordinary mode when the item is absent. |

### Folder background

`HKEY_CLASSES_ROOT\Directory\Background\shell`

| Registry key | Classic | Primary | Classic label or registry evidence |
| --- | --- | --- | --- |
| `AnyCode` | Ordinary | Unseen | **Open with Visual Studio**. Static Visual Studio verb. “Open with Code” in App extensions names a different application. |
| `cmd` | No match | Unseen | Extended together with HideBasedOnVelocityId=6527944. Absent in both queries. |
| `git_gui` | Ordinary | Unseen | **Open Git GUI here**. Static Git GUI command with an icon. |
| `git_shell` | Ordinary | Unseen | **Open Git Bash here**. Static Git Bash command with an icon. |
| `JetBrains Rider` | Ordinary | Unseen | **Open Folder as JetBrains Rider Project**. Static folder-project command and icon. |
| `Powershell` | Extended only | Unseen | **Open PowerShell window here**. Extended together with ShowBasedOnVelocityId=6527944. |
| `PowerShell7x64` | Ordinary | Unseen | **PowerShell 7**. References the shared PowerShell 7 cascade via ExtendedSubCommandsKey. |
| `WizTree` | Ordinary | Unseen | **WizTree**. Static executable command with an icon. |
| `WSL` | Extended only | Unseen | **Open Linux shell here**. Extended. Its command text is present even in ordinary mode when the item is absent. |

## Registry property comparison

Counts below are per direct registration and reflect **presence**. Names are compared without regard to case. Registry values can independently control presentation, implementation or eligibility, so frequency alone does not establish a rule. The JSON includes every value at every depth, including values present only under auxiliary or submenu keys.

| Value or structural child | Ordinary | Extended only | No match |
| --- | ---: | ---: | ---: |
| `(default)` | 19 | 6 | 10 |
| `AppliesTo` | 1 | 0 | 9 |
| `AttributeMask` | 0 | 0 | 2 |
| `AttributeValue` | 0 | 0 | 2 |
| `child command` | 20 | 6 | 12 |
| `child droptarget` | 0 | 0 | 1 |
| `child shell` | 0 | 0 | 2 |
| `command / (default)` | 16 | 6 | 12 |
| `command / DelegateExecute` | 4 | 0 | 2 |
| `CommandStateHandler` | 2 | 0 | 0 |
| `CommandStateSync` | 2 | 0 | 3 |
| `DefaultAppliesTo` | 0 | 0 | 1 |
| `ExplorerCommandHandler` | 1 | 0 | 3 |
| `Extended` | 0 | 6 | 3 |
| `ExtendedSubCommandsKey` | 4 | 0 | 2 |
| `HasLUAShield` | 1 | 0 | 1 |
| `HideBasedOnVelocityId` | 0 | 0 | 3 |
| `HideInSafeMode` | 1 | 0 | 0 |
| `Icon` | 21 | 0 | 0 |
| `ImpliedSelectionModel` | 0 | 0 | 2 |
| `LegacyDisable` | 0 | 0 | 2 |
| `MUIVerb` | 6 | 0 | 2 |
| `MultiSelectModel` | 3 | 0 | 9 |
| `NeverDefault` | 3 | 0 | 0 |
| `NoWorkingDirectory` | 0 | 6 | 3 |
| `Position` | 2 | 0 | 4 |
| `ProgrammaticAccessOnly` | 0 | 0 | 1 |
| `SettingsUri` | 2 | 0 | 0 |
| `ShowBasedOnVelocityId` | 0 | 3 | 0 |
| `SkipCloudDownload` | 2 | 0 | 0 |
| `SuppressionPolicy` | 0 | 0 | 2 |

## How the evidence was collected

- **Registry.** The 64-bit merged `HKEY_CLASSES_ROOT` view was enumerated recursively. The five root trees contained 99 keys including the five `shell` roots and 214 value records. Enumerated data was retained without environment-variable expansion. Indirect resources were resolved separately when possible. The three distinct `ExtendedSubCommandsKey` references were also read. Shell handler implementation code, registry ACLs and unrelated hives are outside this property inventory.
- **Classic menus.** For selected objects, obtain `IContextMenu` from the parent through `IShellFolder::GetUIObjectOf`. For backgrounds, obtain it from `IShellFolder::CreateViewObject`, using the Shell desktop namespace for the actual desktop class. Build an in-memory menu with `QueryContextMenu` and read its labels, enabled state and optional canonical verbs. The selection queries allowed rename (`CMF_CANRENAME`). Repeat with `CMF_EXTENDEDVERBS`. No menu command was invoked. Explorer can contribute additional host commands such as View and Refresh. [Selection objects](https://learn.microsoft.com/en-us/windows/win32/api/shobjidl_core/nf-shobjidl_core-ishellfolder-getuiobjectof) · [Shell menu flags](https://learn.microsoft.com/en-us/windows/win32/api/shobjidl_core/nf-shobjidl_core-icontextmenu-querycontextmenu)
- **Nested entries.** The shared PowerShell 7 reference contains `openpwsh` and `runas`. The classic query populated both labels on the selected folder and drive after submenu initialization. On the two background queries it returned the parent but no populated child rows. The two File ownership definitions each contain `Shell\Decrypt`. Their parent had no canonical match on either selected object. Other lazy submenus in the JSON record the returned contents at capture time.
- **Primary menus.** A real Explorer window was used to right-click the file, folder, drive and empty folder background. App extensions was opened wherever present. The desktop wallpaper was unavailable as a targetable window, so the desktop column reports only classic results. No Shell verb or registry mutation was executed.

For the module, use this inventory to test a conservative classifier. A missing menu match is insufficient grounds for deletion, and a visible label cannot authorize editing an unknown backing key.
