function Set-WcmItemProperty {
    <#
    .SYNOPSIS
        Update only the supplied properties on an existing supported item.
    .EXAMPLE
        Set-WcmItemProperty -Target File -LiteralKeyPath 'Tools\Inspect' -Metadata @{ Project = 'Tools' } -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName='Path')]
    [OutputType('Wcm.MenuItem')]
    param (
        [Parameter(Mandatory, ParameterSetName = 'Path')]
        [ValidateSet('File', 'Directory', 'Desktop', 'Drive')]
        [string] $Target,

        [Parameter(Mandatory, ParameterSetName = 'Path')]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter([WcmMenuPathCompleter])]
        [string] $LiteralKeyPath,

        [Parameter(Mandatory, ValueFromPipeline, ParameterSetName = 'Object')]
        [PSTypeName('Wcm.MenuItem')]
        [psobject] $InputObject,

        [ValidateSet('CurrentUser', 'LocalMachine')]
        [string] $Scope,

        [ValidateNotNullOrEmpty()]
        [string] $Name,

        [ValidateNotNullOrEmpty()]
        [string] $Command,

        [AllowEmptyString()]
        [string] $IconPath,
        [switch] $Extended,
        [ValidateSet('', 'Top', 'Bottom')]
        [string] $Position,

        [ValidateSet('', 'Single', 'Batch', 'PerItem')]
        [string] $SelectionMode,
        [psobject] $AppliesTo,
        [switch] $ShowUacShield,

        [ValidateNotNull()]
        [System.Collections.IDictionary] $Metadata,

        [ValidateNotNullOrEmpty()]
        [string[]] $RemoveMetadataKey
    )
    process {
        try {
            Invoke-WcmChange 'Set' $PSBoundParameters $PSCmdlet
        }
        catch {
            $PSCmdlet.WriteError($_)
        }
    }
}
