function Get-WcmChildItem {
    <#
    .SYNOPSIS
        List supported menu children from a class root or group.
    .EXAMPLE
        Get-WcmChildItem -Target Directory -Scope CurrentUser -Recurse
    #>
    [CmdletBinding()]
    [OutputType('Wcm.MenuItem')]
    param (
        [Parameter(Mandatory)]
        [ValidateSet('File','Directory','Desktop','Drive')]
        [string] $Target,

        [ValidateSet('Effective','CurrentUser','LocalMachine')]
        [string] $Scope = 'Effective',

        [Parameter(ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter([WcmMenuPathCompleter])]
        [string[]] $LiteralKeyPath,

        [switch] $Recurse,
        [uint32] $Depth
    )
    process {
        $levels = [long]$Depth
        if ($Recurse -and !$PSBoundParameters.ContainsKey('Depth')) { $levels = [long]::MaxValue }
        [ArgumentCompleter([WcmMenuPathCompleter])]
        $paths = $LiteralKeyPath
        if (!$PSBoundParameters.ContainsKey('LiteralKeyPath')) { $paths = @('') }
        foreach ($path in $paths) {
            try {
                $loc = New-WcmLocation $Target $Scope $path
                if ($path) {
                    $shape = Get-WcmRequiredShape $loc
                    if ($shape.Type -eq 'Command') {
                        ConvertTo-WcmItem $loc $shape
                        continue
                    }
                    $body = $shape.Body
                } else { $body = $loc.Store.Read("$($loc.Path)\shell") }
                if ($body) { Get-WcmChildren $loc $body $levels }
            } catch { $PSCmdlet.WriteError($_) }
        }
    }
}
