# Windows .NET backend

`Wcm.Windows` is the Windows-specific .NET library used by `PSWindowsContextMenuManager`. Its first extraction contains the transactional registry store and the typed registry snapshots consumed by the existing PowerShell item classifier and mutation functions. The item-shape rules and PowerShell command semantics remain in the module for now.

## Runtime targets

- Windows PowerShell 5.1 loads `net452/Wcm.Windows.dll`.
- PowerShell 7 loads `netstandard2.0/Wcm.Windows.dll`.

The module loader selects the assembly for the active PowerShell edition. When importing a source checkout without a built assembly, it compiles `Wcm.Windows/RegistryStore.cs` with `Add-Type`. Published module packages contain the compiled target assemblies and do not need the .NET SDK at import time.

## Build and test

The package test runner builds both target frameworks when a .NET SDK is available. It copies the built assemblies and their dependencies into the staged module package, then tests that package under the current PowerShell host. Without an SDK, it uses `Add-Type -OutputAssembly` to create a temporary assembly for the current host and tests the module's compiled-assembly loading path. That fallback is only for local tests; it does not produce distributable `net452` and `netstandard2.0` builds. CI should use the actual project targets.

```powershell
./tests/Invoke-Tests.ps1 -PesterManifest 'C:\path\to\Pester\5.7.1\Pester.psd1'
```

The project restores `Microsoft.NETFramework.ReferenceAssemblies` for `net452` and `Microsoft.Win32.Registry` for `netstandard2.0`. Network access to NuGet is needed on the first build unless those packages are already cached.

## Boundary

The .NET assembly owns low-level Windows registry access and transaction handling. The PowerShell module continues to own cmdlet binding, pipeline behavior, path completion, PowerShell errors, `-WhatIf`, and `Wcm.MenuItem` snapshots. Future Windows domain operations can move into this assembly as a separate compatibility-checked step; this initial extraction does not claim that all menu semantics have moved out of PowerShell.
