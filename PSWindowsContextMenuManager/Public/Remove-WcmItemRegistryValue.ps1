function Remove-WcmItemRegistryValue {
    <#
    .SYNOPSIS
        Remove an additional native registry value from a supported menu item.
    .EXAMPLE
        Remove-WcmItemRegistryValue -Target File -Scope CurrentUser -LiteralKeyPath 'Tools\Inspect' -Name NoWorkingDirectory -WhatIf
    .EXAMPLE
        $item | Remove-WcmItemRegistryValue -Name CommandFlags -Confirm
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName='Path')]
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

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Name
    )
    process {
        try {
            Invoke-WcmItemRegistryValueChange 'Remove' $PSBoundParameters $PSCmdlet
        }
        catch {
            $PSCmdlet.WriteError($_)
        }
    }
}
