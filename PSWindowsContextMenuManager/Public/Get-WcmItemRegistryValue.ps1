function Get-WcmItemRegistryValue {
    <#
    .SYNOPSIS
        Read additional native registry values on a supported menu item.
    .DESCRIPTION
        Built-in item properties such as Name, IconPath, AppliesTo, and SelectionMode
        are returned by Get-WcmItem and are excluded from this command.
    .EXAMPLE
        Get-WcmItemRegistryValue -Target File -Scope CurrentUser -LiteralKeyPath 'Tools\Inspect'
    .EXAMPLE
        $item | Get-WcmItemRegistryValue -Name NoWorkingDirectory
    #>
    [CmdletBinding(DefaultParameterSetName='Path')]
    [OutputType('Wcm.ItemRegistryValue')]
    param (
        [Parameter(Mandatory, ParameterSetName = 'Path')]
        [ValidateSet('File', 'Directory', 'Desktop', 'Drive')]
        [string] $Target,

        [Parameter(Mandatory, ParameterSetName = 'Path', ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter([WcmMenuPathCompleter])]
        [string[]] $LiteralKeyPath,

        [Parameter(Mandatory, ParameterSetName = 'Object', ValueFromPipeline)]
        [PSTypeName('Wcm.MenuItem')]
        [psobject] $InputObject,

        [ValidateSet('Effective', 'CurrentUser', 'LocalMachine')]
        [string] $Scope,

        [AllowEmptyString()]
        [string] $Name
    )
    process {
        if ($PSCmdlet.ParameterSetName -eq 'Path') {
            $paths = $LiteralKeyPath
        }
        else {
            $paths = @($InputObject)
        }
        foreach ($valuePath in $paths) {
            try {
                $parameters = @{} + $PSBoundParameters
                if ($PSCmdlet.ParameterSetName -eq 'Path') {
                    $parameters['LiteralKeyPath'] = $valuePath
                }
                else {
                    $parameters['InputObject'] = $valuePath
                }
                $location = Resolve-WcmItemReadLocation $parameters
                $shape = Get-WcmRequiredShape $location
                if ($PSCmdlet.ParameterSetName -eq 'Object' -and $shape.Type -ne $valuePath.Type) {
                    throw "The item type at '$($location.RegistryPath)' has changed. Read the item again."
                }
                if ($PSBoundParameters.ContainsKey('Name')) {
                    Assert-WcmAdditionalValueName $Name
                    if (-not $shape.AdditionalValues.ContainsKey($Name)) {
                        throw "Additional registry value '$Name' does not exist on '$($location.KeyPath)'."
                    }
                    ConvertTo-WcmItemRegistryValue $location $shape.Type $Name $shape.AdditionalValues[$Name]
                }
                else {
                    foreach ($entry in $shape.AdditionalValues.GetEnumerator() | Sort-Object Key) {
                        ConvertTo-WcmItemRegistryValue $location $shape.Type $entry.Key $entry.Value
                    }
                }
            }
            catch {
                $PSCmdlet.WriteError($_)
            }
        }
    }
}
