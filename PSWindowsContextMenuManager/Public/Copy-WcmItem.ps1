function Copy-WcmItem {
    <#
    .SYNOPSIS
        Copy a supported item or group to a new final logical path.
    .EXAMPLE
        Copy-WcmItem -Target File -LiteralKeyPath Tools -DestinationTarget Directory -DestinationKeyPath Tools -WhatIf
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
        try { Invoke-WcmChange 'Copy' $PSBoundParameters $PSCmdlet }
        catch { $PSCmdlet.WriteError($_) }
    }
}
