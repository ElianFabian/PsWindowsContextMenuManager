#Requires -Version 5.1
[CmdletBinding()]
param([string] $PesterManifest)

$ErrorActionPreference = 'Stop'
if ($PesterManifest) { Import-Module $PesterManifest -ErrorAction Stop }
else { Import-Module Pester -ErrorAction Stop }
$pester = Get-Module Pester
if (!$pester -or $pester.Version -lt [version]'5.0') {
    throw "This test suite requires Pester 5 or later; found Pester $($pester.Version). Install Pester 5.7.1 and pass its manifest with -PesterManifest."
}

$repo = Split-Path $PSScriptRoot
$moduleName = 'PSWindowsContextMenuManager'
$testFiles = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.Tests.ps1' -File | ForEach-Object FullName)
$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
$leaf = 'Wcm.PackageTests-' + [guid]::NewGuid().ToString('N')
$stage = Join-Path $temp $leaf
$null = New-Item -Path $stage -ItemType Directory -ErrorAction Stop
$moduleSource = Join-Path $repo $moduleName
$moduleStage = Join-Path $stage $moduleName
$testHost = if ($PSVersionTable.PSEdition -eq 'Desktop') {
    Join-Path $PSHOME 'powershell.exe'
}
else {
    Join-Path $PSHOME 'pwsh.exe'
}
try {
    $null = New-Item -Path $moduleStage -ItemType Directory -ErrorAction Stop
    Copy-Item -Path (Join-Path $moduleSource '*') -Destination $moduleStage -Recurse -Force

    $dotnet = Get-Command dotnet -ErrorAction SilentlyContinue
    $sdks = @()
    if ($dotnet) { $sdks = @(& $dotnet.Source --list-sdks 2>$null) }
    if ($sdks.Count) {
        $project = Join-Path $repo 'Wcm.Windows/Wcm.Windows.csproj'
        foreach ($framework in 'net452','netstandard2.0') {
            $output = Join-Path $stage "backend-build/$framework"
            & $dotnet.Source publish $project --configuration Release --framework $framework --output $output --nologo
            if ($LASTEXITCODE -ne 0) { throw "Failed to build Wcm.Windows for $framework." }
            $assemblies = @(Get-ChildItem -LiteralPath $output -Filter '*.dll' -File)
            if (-not ($assemblies | Where-Object Name -eq 'Wcm.Windows.dll')) {
                throw "Build output for $framework does not contain Wcm.Windows.dll."
            }
            $library = Join-Path $moduleStage "lib/$framework"
            $null = New-Item -Path $library -ItemType Directory -Force
            $assemblies | Copy-Item -Destination $library -Force
        }
    }
    else {
        # Without the SDK, compile a temporary assembly for this test host only.
        # CI and release packages build the actual net452 and netstandard2.0 targets.
        $framework = if ($PSVersionTable.PSEdition -eq 'Desktop') { 'net452' } else { 'netstandard2.0' }
        $library = Join-Path $moduleStage "lib/$framework"
        $null = New-Item -Path $library -ItemType Directory -Force
        $assembly = Join-Path $library 'Wcm.Windows.dll'
        $compileWorker = Join-Path $PSScriptRoot 'Compile-HostBackend.ps1'
        & $testHost -NoLogo -NoProfile -ExecutionPolicy Bypass -File $compileWorker `
            -SourcePath @(Get-ChildItem -LiteralPath (Join-Path $repo 'Wcm.Windows') -Filter '*.cs' -File | ForEach-Object FullName) `
            -OutputAssembly $assembly
        if ($LASTEXITCODE -ne 0) { throw 'Failed to compile a host-local backend assembly.' }
    }

    $package = Join-Path $stage 'module.zip'
    Compress-Archive -LiteralPath $moduleStage -DestinationPath $package
    $unpacked = Join-Path $stage 'unpacked'
    Expand-Archive -LiteralPath $package -DestinationPath $unpacked
    $moduleDir = Join-Path $unpacked $moduleName
    $manifestPath = Join-Path $moduleDir "$moduleName.psd1"
    $null = Test-ModuleManifest -Path $manifestPath
    $unexpected = @(Get-ChildItem -LiteralPath $moduleDir -File -Recurse | Where-Object {
        $_.Extension -notin '.ps1','.psd1','.psm1','.ps1xml','.cs','.dll' -or $_.Name -like '*.Tests.ps1'
    })
    if ($unexpected.Count) { throw "Unexpected package content: $($unexpected.FullName -join ', ')" }
    $testWorker = Join-Path $PSScriptRoot 'Invoke-PesterContainer.ps1'
    $pesterManifest = Join-Path $pester.ModuleBase 'Pester.psd1'
    & $testHost -NoLogo -NoProfile -ExecutionPolicy Bypass -File $testWorker `
        -PesterManifest $pesterManifest -ModuleManifest $manifestPath -TestFile ($testFiles -join ';')
    if ($LASTEXITCODE -ne 0) { throw 'Package integration tests failed.' }
} finally {
    $module = Get-Module $moduleName
    if ($module -and $module.ModuleBase -eq $moduleDir) { Remove-Module $module }
    $resolved = [IO.Path]::GetFullPath($stage)
    if ((Split-Path $resolved) -ne $temp -or (Split-Path $resolved -Leaf) -cne $leaf) {
        throw "Unexpected temporary package path '$resolved'."
    }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}
