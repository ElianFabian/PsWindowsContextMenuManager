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
        foreach ($keyPath in $LiteralKeyPath) {
            try {
                $loc = New-WcmLocation $Target $Scope $keyPath
                ConvertTo-WcmItem $loc (Get-WcmRequiredShape $loc)
            } catch { $PSCmdlet.WriteError($_) }
        }
    }
}
