function Invoke-WcmItem {
    <#
    .SYNOPSIS
        Open Registry Editor at a supported menu item using RegJump.
    .EXAMPLE
        Invoke-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath 'Tools\Inspect'
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [ValidateSet('File','Directory','Desktop','Drive')]
        [string] $Target,

        [ValidateSet('Effective','CurrentUser','LocalMachine')]
        [string] $Scope = 'Effective',

        [Parameter(Mandatory, ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter([WcmMenuPathCompleter])]
        [string[]] $LiteralKeyPath
    )
    process {
        foreach ($keyPath in $LiteralKeyPath) {
            try {
                $loc = New-WcmLocation $Target $Scope $keyPath
                $null = Get-WcmRequiredShape $loc
                Open-WcmRegistryEditor ($loc.RegistryPath.Substring('Registry::'.Length))
            } catch { $PSCmdlet.WriteError($_) }
        }
    }
}
