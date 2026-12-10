function ConvertTo-WcmRegistryPath {
    <#
    .SYNOPSIS
        Resolve a supported item or target class to a registry path.
    .EXAMPLE
        ConvertTo-WcmRegistryPath -Target Drive -Scope CurrentUser
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [ValidateSet('File','Directory','Desktop','Drive')]
        [string] $Target,

        [ValidateSet('Effective','CurrentUser','LocalMachine')]
        [string] $Scope = 'Effective',

        [Parameter(ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter([WcmMenuPathCompleter])]
        [string[]] $LiteralKeyPath
    )
    process {
        if (!$PSBoundParameters.ContainsKey('LiteralKeyPath')) {
            (New-WcmLocation $Target $Scope '').RegistryPath
        }
        foreach ($keyPath in $LiteralKeyPath) {
            try {
                $loc = New-WcmLocation $Target $Scope $keyPath
                $null = Get-WcmRequiredShape $loc
                $loc.RegistryPath
            } catch { $PSCmdlet.WriteError($_) }
        }
    }
}
