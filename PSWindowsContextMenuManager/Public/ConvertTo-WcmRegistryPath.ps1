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
        $reader = New-WcmReader
        if (!$PSBoundParameters.ContainsKey('LiteralKeyPath')) {
            Invoke-WcmApi { $reader.GetRegistryPath($Target, $Scope, $null) }
        }
        foreach ($keyPath in $LiteralKeyPath) {
            try { (Invoke-WcmApi { $reader.GetItem($Target, $keyPath, $Scope) }).RegistryPath }
            catch { $PSCmdlet.WriteError($_) }
        }
    }
}
