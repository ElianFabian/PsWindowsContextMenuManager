function Move-WcmItem {
    <#
    .SYNOPSIS
        Move or rename an entire supported menu item atomically.
    .EXAMPLE
        Move-WcmItem -Target File -LiteralKeyPath 'Tools\Inspect' -DestinationKeyPath 'Tools\InspectText' -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName='Path')]
    [OutputType('Wcm.MenuItem')]
    param (
        [Parameter(Mandatory, ParameterSetName='Path')]
        [ValidateSet('File','Directory','Desktop','Drive')]
        [string] $Target,

        [Parameter(Mandatory, ParameterSetName='Path')]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter([WcmMenuPathCompleter])]
        [string] $LiteralKeyPath,

        [Parameter(Mandatory, ValueFromPipeline, ParameterSetName='Object')]
        [PSTypeName('Wcm.MenuItem')]
        [psobject] $InputObject,

        [ValidateSet('CurrentUser','LocalMachine')]
        [string] $Scope,

        [ArgumentCompleter([WcmMenuPathCompleter])]
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string] $DestinationKeyPath,
        [Alias('DestinationType')][ValidateSet('File','Directory','Desktop','Drive')][string] $DestinationTarget,
        [ValidateSet('CurrentUser','LocalMachine')][string] $DestinationScope
    )
    process {
        try { Invoke-WcmChange 'Move' $PSBoundParameters $PSCmdlet }
        catch { $PSCmdlet.WriteError($_) }
    }
}
