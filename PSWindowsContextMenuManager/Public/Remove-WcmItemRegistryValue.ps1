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
            $ref = Resolve-WcmItemReference $PSBoundParameters 'CurrentUser'
            $editor = New-WcmEditor
            $null = Invoke-WcmPendingChange {
                $editor.PrepareRemoveRegistryValue($ref.Target, $ref.Scope, $ref.KeyPath, $Name, $ref.ExpectedType)
            } $PSCmdlet
        }
        catch {
            $PSCmdlet.WriteError($_)
        }
    }
}
