function Invoke-WcmItem {
    <#
    .SYNOPSIS
        Open Registry Editor at a supported menu item.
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
        $reader = New-WcmReader
        foreach ($keyPath in $LiteralKeyPath) {
            try {
                $item = Invoke-WcmApi { $reader.GetItem($Target, $keyPath, $Scope) }
                Open-WcmRegistryEditor $item.RegistryPath
            } catch { $PSCmdlet.WriteError($_) }
        }
    }
}
