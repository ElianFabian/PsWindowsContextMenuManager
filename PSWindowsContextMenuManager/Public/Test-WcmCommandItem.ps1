function Test-WcmCommandItem {
    <#
    .SYNOPSIS
        Test whether each path identifies a supported command.
    .EXAMPLE
        Test-WcmCommandItem -Target File -LiteralKeyPath 'Tools\Inspect'
    #>
    [CmdletBinding()]
    [OutputType([bool])]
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
                $item = Invoke-WcmApi { $reader.TryGetItem($Target, $keyPath, $Scope) }
                $null -ne $item -and $item.Type -eq [Wcm.Windows.MenuItemType]::Command
            } catch { $PSCmdlet.WriteError($_) }
        }
    }
}
