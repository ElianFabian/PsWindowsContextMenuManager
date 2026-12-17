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
        try {
            $ref = Resolve-WcmItemReference $PSBoundParameters 'CurrentUser'
            # Typed copies; PowerShell variable names ignore case, so they cannot reuse the parameter names.
            $toTarget = if ($DestinationTarget) { [Wcm.Windows.MenuTarget] $DestinationTarget } else { $null }
            $toScope = if ($DestinationScope) { [Wcm.Windows.MenuScope] $DestinationScope } else { $null }
            $editor = New-WcmEditor
            $item = Invoke-WcmPendingChange {
                $editor.PrepareMove($ref.Target, $ref.Scope, $ref.KeyPath, $DestinationKeyPath,
                    $toTarget, $toScope, $ref.ExpectedType)
            } $PSCmdlet
            if ($item) { ConvertTo-WcmItem $item }
        }
        catch { $PSCmdlet.WriteError($_) }
    }
}
