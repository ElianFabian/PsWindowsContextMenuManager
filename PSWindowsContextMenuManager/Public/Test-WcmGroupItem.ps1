function Test-WcmGroupItem {
    <#
    .SYNOPSIS
        Test whether each path identifies a supported group.
    .EXAMPLE
        Test-WcmGroupItem -Target File -LiteralKeyPath Tools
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
                (Find-WcmShape $loc).Type -eq 'Group'
            } catch { $PSCmdlet.WriteError($_) }
        }
    }
}
