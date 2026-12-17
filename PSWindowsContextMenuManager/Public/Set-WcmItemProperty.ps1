function Set-WcmItemProperty {
    <#
    .SYNOPSIS
        Update only the supplied properties on an existing supported item.
    .EXAMPLE
        Set-WcmItemProperty -Target File -LiteralKeyPath 'Tools\Inspect' -Name 'Inspect file' -WhatIf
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
        [switch] $ShowUacShield
    )
    process {
        try {
            $ref = Resolve-WcmItemReference $PSBoundParameters 'CurrentUser'
            $changes = New-WcmItemChanges $PSBoundParameters
            $editor = New-WcmEditor
            $item = Invoke-WcmPendingChange {
                $editor.PrepareUpdate($ref.Target, $ref.Scope, $ref.KeyPath, $changes, $ref.ExpectedType)
            } $PSCmdlet
            if ($item) { ConvertTo-WcmItem $item }
        }
        catch {
            $PSCmdlet.WriteError($_)
        }
    }
}
