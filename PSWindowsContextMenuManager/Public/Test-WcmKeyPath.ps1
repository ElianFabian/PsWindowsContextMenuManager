function Test-WcmKeyPath {
    <#
    .SYNOPSIS
        Test whether each path identifies a supported menu item.
    .EXAMPLE
        Test-WcmKeyPath -Target Drive -LiteralKeyPath Tools,Inspect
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
                $null -ne (Find-WcmShape $loc)
            } catch { $PSCmdlet.WriteError($_) }
        }
    }
}
