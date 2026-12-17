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
        try {
            $ref = Resolve-WcmItemReference $PSBoundParameters 'CurrentUser'
            # Typed copies; PowerShell variable names ignore case, so they cannot reuse the parameter names.
            $toTarget = if ($DestinationTarget) { [Wcm.Windows.MenuTarget] $DestinationTarget } else { $null }
            $toScope = if ($DestinationScope) { [Wcm.Windows.MenuScope] $DestinationScope } else { $null }
            $editor = New-WcmEditor
            $item = Invoke-WcmPendingChange {
                $editor.PrepareCopy($ref.Target, $ref.Scope, $ref.KeyPath, $DestinationKeyPath,
                    $toTarget, $toScope, $ref.ExpectedType)
            } $PSCmdlet
            if ($item) { ConvertTo-WcmItem $item }
        }
        catch { $PSCmdlet.WriteError($_) }
    }
}
