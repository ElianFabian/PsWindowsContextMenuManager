function Get-WcmItem {
    <#
    .SYNOPSIS
        Read a supported command or group by its literal menu path.
    .EXAMPLE
        Get-WcmItem -Target File -LiteralKeyPath 'Tools\Inspect'
    #>
    [CmdletBinding()]
    [OutputType('Wcm.MenuItem')]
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
            try { ConvertTo-WcmItem (Invoke-WcmApi { $reader.GetItem($Target, $keyPath, $Scope) }) }
            catch { $PSCmdlet.WriteError($_) }
        }
    }
}
