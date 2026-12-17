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
        # -Depth counts levels below the direct children; the reader counts item levels.
        $maxDepth = [int][Math]::Min([long]$Depth + 1, [int]::MaxValue)
        if ($Recurse -and !$PSBoundParameters.ContainsKey('Depth')) { $maxDepth = [int]::MaxValue }
        $paths = $LiteralKeyPath
        if (!$PSBoundParameters.ContainsKey('LiteralKeyPath')) { $paths = @($null) }
        $reader = New-WcmReader
        foreach ($path in $paths) {
            try {
                $children = Invoke-WcmApi { $reader.GetChildItems($Target, $path, $Scope, $maxDepth) }
                foreach ($child in $children) { ConvertTo-WcmItem $child }
            } catch { $PSCmdlet.WriteError($_) }
        }
    }
}
