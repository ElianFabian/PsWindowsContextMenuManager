function Remove-WcmItem {
    <#
    .SYNOPSIS
        Remove a supported item, checking all affected children first.
    .EXAMPLE
        Remove-WcmItem -Target File -LiteralKeyPath Tools -Recurse -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName='Path')]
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

        [switch] $Recurse
    )
    process {
        try { Invoke-WcmChange 'Remove' $PSBoundParameters $PSCmdlet }
        catch { $PSCmdlet.WriteError($_) }
    }
}
