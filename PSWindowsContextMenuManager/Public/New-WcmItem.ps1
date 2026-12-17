function New-WcmItem {
    <#
    .SYNOPSIS
        Create a custom static command or local cascading menu group.
    .EXAMPLE
        New-WcmItem -Target File -Type Group -Key MyTools -Name 'My tools' -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('Wcm.MenuItem')]
    param (
        [Parameter(Mandatory)]
        [ValidateSet('File', 'Directory', 'Desktop', 'Drive')]
        [string] $Target,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Key,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Name,

        [ValidateSet('Command', 'Group')]
        [string] $Type = 'Command',

        [ValidateSet('CurrentUser', 'LocalMachine')]
        [string] $Scope = 'CurrentUser',

        [ArgumentCompleter([WcmMenuPathCompleter])]
        [ValidateNotNullOrEmpty()]
        [string] $ParentLiteralKeyPath,

        [string] $Command,
        [string] $IconPath,
        [switch] $Extended,

        [ValidateSet('Top', 'Bottom')]
        [string] $Position,

        [ValidateSet('Single', 'Batch', 'PerItem')]
        [string] $SelectionMode,

        [psobject] $AppliesTo,
        [switch] $ShowUacShield
    )
    process {
        try {
            $changes = New-WcmItemChanges $PSBoundParameters
            $editor = New-WcmEditor
            $item = Invoke-WcmPendingChange {
                $editor.PrepareCreate($Target, $Scope, $ParentLiteralKeyPath, $Key, $Type, $changes)
            } $PSCmdlet
            if ($item) { ConvertTo-WcmItem $item }
        }
        catch {
            $PSCmdlet.WriteError($_)
        }
    }
}
