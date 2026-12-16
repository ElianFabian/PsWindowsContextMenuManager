function Set-WcmItemRegistryValue {
    <#
    .SYNOPSIS
        Create or update an additional native registry value on a supported menu item.
    .EXAMPLE
        Set-WcmItemRegistryValue -Target File -Scope CurrentUser -LiteralKeyPath 'Tools\Inspect' -Name NoWorkingDirectory -Kind String -Value ''
    .EXAMPLE
        $item | Set-WcmItemRegistryValue -Name CommandFlags -Kind DWord -Value ([uint32]0x20) -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName='Path')]
    [OutputType('Wcm.ItemRegistryValue')]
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
        [string] $Name,

        [Parameter(Mandatory)]
        [ValidateSet('String', 'ExpandString', 'DWord', 'QWord', 'MultiString', 'Binary')]
        [string] $Kind,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [AllowNull()]
        [object] $Value
    )
    process {
        try {
            Invoke-WcmItemRegistryValueChange 'Set' $PSBoundParameters $PSCmdlet
        }
        catch {
            $PSCmdlet.WriteError($_)
        }
    }
}
