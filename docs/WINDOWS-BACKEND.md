# Windows .NET backend

`Wcm.Windows` is the Windows-specific .NET library that holds all of `PSWindowsContextMenuManager`'s behavior. The PowerShell module is one front end over it; it is meant to be reusable from others, such as a CLI.

| File | Contents |
| --- | --- |
| `RegistryStore.cs` | Transactional registry access (`RegistryTransaction`, `RegistryStore`). |
| `MenuModel.cs` | Public enums and the `ContextMenuItem` and `MenuItemRegistryValue` snapshots. |
| `MenuRegistry.cs` | `MenuRegistryRoot` and the internal mapping from target, scope and key path to registry keys. |
| `MenuItemInspector.cs` | Internal classifier for supported command and group layouts. |
| `ContextMenuReader.cs` | Read API. A reader can run inside a `RegistryTransaction` to see uncommitted changes. |
| `ContextMenuEditor.cs` | Write API: `MenuItemChanges`, `PendingMenuChange<T>` and `ContextMenuEditor`. |
| `MenuCondition.cs` | Typed `AppliesTo` conditions compiled to AQS. |
| `MenuKeyPath.cs`, `MenuRegistryValues.cs` | Key path rules, and the reserved names and data rules for additional registry values. |
| `RegistryEditorLauncher.cs` | Opens Registry Editor at a key. |

Reader and editor constructors accept a `MenuRegistryRoot` for each scope; the tests use this to work on an isolated fixture under `HKCU\Software\Wcm.Tests.<guid>`.

## Runtime targets

- Windows PowerShell 5.1 loads `net452/Wcm.Windows.dll`.
- PowerShell 7 loads `netstandard2.0/Wcm.Windows.dll`.

The module loader selects the assembly for the active PowerShell edition. When importing a source checkout without a built assembly, it compiles every `Wcm.Windows/*.cs` source file with `Add-Type`. Published module packages contain the compiled target assemblies and do not need the .NET SDK at import time.

## Build and test

The package test runner builds both target frameworks when a .NET SDK is available. It copies the built assemblies and their dependencies into the staged module package, then tests that package under the current PowerShell host. Without an SDK, it uses `Add-Type -OutputAssembly` to create a temporary assembly for the current host and tests the module's compiled-assembly loading path. That fallback is only for local tests; it does not produce distributable `net452` and `netstandard2.0` builds. CI should use the actual project targets.

```powershell
./tests/Invoke-Tests.ps1 -PesterManifest 'C:\path\to\Pester\5.7.1\Pester.psd1'
```

The project restores `Microsoft.NETFramework.ReferenceAssemblies` for `net452` and `Microsoft.Win32.Registry` for `netstandard2.0`. Network access to NuGet is needed on the first build unless those packages are already cached.

## Boundary

The .NET assembly owns every menu rule: registry access and transactions, the supported layouts, validation and error messages, writes, additional registry values, conditions and key paths. Each editor operation runs in two phases. `Prepare…` validates the request inside a new transaction and returns a `PendingMenuChange` whose `Action` and `Target` describe it; `Commit()` writes and commits it, and `Dispose()` discards it. This lets a front end ask for confirmation, or show a preview, between validation and writing.

The PowerShell module (`Private/Api.ps1`) only adapts the API: it binds parameters and pipeline input, calls `ShouldProcess` with the pending change's `Action` and `Target` before `Commit()`, reports errors as PowerShell errors, completes paths, and converts results to `Wcm.MenuItem` and `Wcm.ItemRegistryValue` objects. New behavior belongs in `Wcm.Windows`, with tests in `tests/ContextMenuEditor.Tests.ps1` or `tests/ContextMenuReader.Tests.ps1`.
