#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $PesterManifest,

    [Parameter(Mandatory)]
    [string] $ModuleManifest,

    [Parameter(Mandatory)]
    # One or more test file paths separated by semicolons (process arguments cannot carry an array).
    [string] $TestFile
)

$ErrorActionPreference = 'Stop'
Import-Module -Name $PesterManifest -ErrorAction Stop
$pester = Get-Module Pester
if (!$pester -or $pester.Version -lt [version]'5.0') {
    throw "This test suite requires Pester 5 or later; found Pester $($pester.Version)."
}

$container = New-PesterContainer -Path ($TestFile -split ';') -Data @{ ModuleManifest = $ModuleManifest }
$result = Invoke-Pester -Container $container -PassThru
if ($result.FailedCount -or !$result.PassedCount -or $result.Result -ne 'Passed') {
    exit 1
}
exit 0
