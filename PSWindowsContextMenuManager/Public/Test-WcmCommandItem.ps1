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
        foreach ($keyPath in $LiteralKeyPath) {
            try {
                $loc = New-WcmLocation $Target $Scope $keyPath
                (Find-WcmShape $loc).Type -eq 'Command'
            } catch { $PSCmdlet.WriteError($_) }
        }
    }
}
