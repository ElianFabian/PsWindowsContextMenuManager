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
$testFile = Join-Path $PSScriptRoot 'Menu.Tests.ps1'
$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
$leaf = 'Wcm.PackageTests-' + [guid]::NewGuid().ToString('N')
$stage = Join-Path $temp $leaf
$null = New-Item -Path $stage -ItemType Directory -ErrorAction Stop
try {
    $package = Join-Path $stage 'module.zip'
    Compress-Archive -LiteralPath (Join-Path $repo $moduleName) -DestinationPath $package
    $unpacked = Join-Path $stage 'unpacked'
    Expand-Archive -LiteralPath $package -DestinationPath $unpacked
    $moduleDir = Join-Path $unpacked $moduleName
    $manifestPath = Join-Path $moduleDir "$moduleName.psd1"
    $null = Test-ModuleManifest -Path $manifestPath
    $unexpected = @(Get-ChildItem -LiteralPath $moduleDir -File -Recurse | Where-Object {
        $_.Extension -notin '.ps1','.psd1','.psm1','.ps1xml','.cs' -or $_.Name -like '*.Tests.ps1'
    })
    if ($unexpected.Count) { throw "Unexpected package content: $($unexpected.FullName -join ', ')" }
    $container = New-PesterContainer -Path $testFile -Data @{ ModuleManifest = $manifestPath }
    $result = Invoke-Pester -Container $container -PassThru
    if ($result.FailedCount -or !$result.PassedCount -or $result.Result -ne 'Passed') {
        throw 'Package integration tests failed.'
    }
} finally {
    $module = Get-Module $moduleName
    if ($module -and $module.ModuleBase -eq $moduleDir) { Remove-Module $module }
    $resolved = [IO.Path]::GetFullPath($stage)
    if ((Split-Path $resolved) -ne $temp -or (Split-Path $resolved -Leaf) -cne $leaf) {
        throw "Unexpected temporary package path '$resolved'."
    }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}
