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
        $paths = if ($PSCmdlet.ParameterSetName -eq 'Path') { $LiteralKeyPath } else { @($InputObject) }
        $reader = New-WcmReader
        foreach ($entry in $paths) {
            try {
                $parameters = @{} + $PSBoundParameters
                if ($PSCmdlet.ParameterSetName -eq 'Path') { $parameters['LiteralKeyPath'] = $entry }
                else { $parameters['InputObject'] = $entry }
                $ref = Resolve-WcmItemReference $parameters 'Effective'
                $item = Invoke-WcmApi { $reader.GetItem($ref.Target, $ref.KeyPath, $ref.Scope, $ref.ExpectedType) }
                if ($PSBoundParameters.ContainsKey('Name')) {
                    ConvertTo-WcmItemRegistryValue (Invoke-WcmApi { $item.GetRegistryValue($Name) })
                }
                else {
                    foreach ($value in $item.GetRegistryValues()) { ConvertTo-WcmItemRegistryValue $value }
                }
            }
            catch {
                $PSCmdlet.WriteError($_)
            }
        }
    }
}
