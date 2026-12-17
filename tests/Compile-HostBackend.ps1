#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string[]] $SourcePath,

    [Parameter(Mandatory)]
    [string] $OutputAssembly
)

$ErrorActionPreference = 'Stop'
Add-Type -Path $SourcePath -OutputAssembly $OutputAssembly -ErrorAction Stop
