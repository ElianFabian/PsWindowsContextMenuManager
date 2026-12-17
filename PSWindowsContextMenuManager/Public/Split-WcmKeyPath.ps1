function Split-WcmKeyPath {
    <#
    .SYNOPSIS
        Split a literal menu path into its parent (default) or leaf.
    .EXAMPLE
        Split-WcmKeyPath -LiteralKeyPath 'Tools\Inspect' -Leaf
    #>
    [CmdletBinding(DefaultParameterSetName='Parent')]
    [OutputType([string])]
    param (
        [Parameter(Mandatory, ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [string[]] $LiteralKeyPath,

        [Parameter(ParameterSetName='Parent')][switch] $Parent,
        [Parameter(ParameterSetName='Leaf')][switch] $Leaf
    )
    process {
        foreach ($path in $LiteralKeyPath) {
            try {
                $logical = Invoke-WcmApi { [Wcm.Windows.MenuKeyPath]::Normalize($path) }
                if ($Leaf) { [Wcm.Windows.MenuKeyPath]::GetLeaf($logical) }
                else { [Wcm.Windows.MenuKeyPath]::GetParent($logical) }
            } catch { $PSCmdlet.WriteError($_) }
        }
    }
}
