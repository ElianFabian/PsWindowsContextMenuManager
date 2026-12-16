<#
.SYNOPSIS
Returns the item value names reserved by the module or unsupported layouts.
.OUTPUTS
Reserved registry value names, using case-insensitive PowerShell matching.
#>
function Get-WcmReservedRegistryValueNames {
    @(
        '', 'Icon', $script:metadataName, 'AppliesTo', 'Extended', 'Position',
        'MUIVerb', 'SubCommands', 'MultiSelectModel', 'HasLUAShield',
        'DelegateExecute', 'ExplorerCommandHandler', 'ExtendedSubCommandsKey',
        'ProgrammaticAccessOnly', 'LegacyDisable'
    )
}

<#
.SYNOPSIS
Validates a registry value name that is not managed by the item API.
.PARAMETER Name
Value name on the item's root registry key.
#>
function Assert-WcmAdditionalValueName {
    param([string] $Name)
    if ([string]::IsNullOrEmpty($Name)) {
        throw 'An additional registry value requires a nonempty name.'
    }
    if ($Name.Length -gt 16383 -or $Name.Contains([char]0)) {
        throw 'The registry value name is invalid or too long.'
    }
    if ($Name -in (Get-WcmReservedRegistryValueNames)) {
        throw "Registry value '$Name' is managed by the item API or belongs to an unsupported item structure."
    }
}

<#
.SYNOPSIS
Converts and validates data for a supported Windows registry value kind.
.PARAMETER Value
Value data supplied by the caller.
.PARAMETER Kind
Registry value kind.
.OUTPUTS
A .NET value accepted by Microsoft.Win32.RegistryKey.SetValue.
#>
function ConvertTo-WcmRegistryValueData {
    param(
        [AllowNull()]
        [object] $Value,

        [ValidateSet('String','ExpandString','DWord','QWord','MultiString','Binary')]
        [string] $Kind
    )
    switch ($Kind) {
        { $_ -in 'String','ExpandString' } {
            if ($Value -isnot [string]) { throw "$Kind values require a string." }
            if ($Value.Contains([char]0)) { throw 'Registry string values cannot contain null characters.' }
            return $Value
        }
        'DWord' {
            if ($Value -is [int]) { return $Value }
            if ($Value -is [uint32]) {
                return [BitConverter]::ToInt32([BitConverter]::GetBytes($Value), 0)
            }
            if ($Value -is [long] -and $Value -ge [int]::MinValue -and $Value -le [uint32]::MaxValue) {
                if ($Value -le [int]::MaxValue) { return [int] $Value }
                return [BitConverter]::ToInt32([BitConverter]::GetBytes([uint32] $Value), 0)
            }
            throw 'DWord values require a 32-bit integer.'
        }
        'QWord' {
            if ($Value -is [long]) { return $Value }
            if ($Value -is [int] -or $Value -is [uint32]) { return [long] $Value }
            if ($Value -is [uint64]) {
                return [BitConverter]::ToInt64([BitConverter]::GetBytes($Value), 0)
            }
            throw 'QWord values require a 64-bit integer.'
        }
        'MultiString' {
            if ($Value -isnot [string[]]) { throw 'MultiString values require a string array.' }
            foreach ($entry in $Value) {
                if ($null -eq $entry -or $entry.Contains([char]0)) {
                    throw 'MultiString entries cannot be null or contain null characters.'
                }
            }
            return ,([string[]] $Value)
        }
        'Binary' {
            if ($Value -isnot [byte[]]) { throw 'Binary values require a byte array.' }
            return ,([byte[]] $Value)
        }
    }
}

<#
.SYNOPSIS
Converts stored signed integer bits to the unsigned registry representation.
.PARAMETER StoredValue
Registry value returned by the storage layer.
.OUTPUTS
The native PowerShell representation of the registry value.
#>
function ConvertFrom-WcmRegistryValueData {
    param($StoredValue)
    switch ($StoredValue.Kind.ToString()) {
        'DWord' {
            if ($StoredValue.Data -is [int]) {
                return [BitConverter]::ToUInt32([BitConverter]::GetBytes($StoredValue.Data), 0)
            }
        }
        'QWord' {
            if ($StoredValue.Data -is [long]) {
                return [BitConverter]::ToUInt64([BitConverter]::GetBytes($StoredValue.Data), 0)
            }
        }
    }
    return ,$StoredValue.Data
}

<#
.SYNOPSIS
Compares stored registry value data without treating arrays as object references.
.PARAMETER Left
First registry value payload.
.PARAMETER Right
Second registry value payload.
.OUTPUTS
True when the payloads are equal.
#>
function Test-WcmRegistryValueDataEqual {
    param($Left, $Right)
    if ($Left -is [byte[]] -and $Right -is [byte[]]) {
        if ($Left.Length -ne $Right.Length) { return $false }
        for ($index = 0; $index -lt $Left.Length; $index++) {
            if ($Left[$index] -ne $Right[$index]) { return $false }
        }
        return $true
    }
    if ($Left -is [string[]] -and $Right -is [string[]]) {
        if ($Left.Length -ne $Right.Length) { return $false }
        for ($index = 0; $index -lt $Left.Length; $index++) {
            if (-not [string]::Equals($Left[$index], $Right[$index], [StringComparison]::Ordinal)) { return $false }
        }
        return $true
    }
    [object]::Equals($Left, $Right)
}

<#
.SYNOPSIS
Builds a public value snapshot from a validated item location.
.PARAMETER Location
Resolved context-menu item location.
.PARAMETER Type
Command or group.
.PARAMETER Name
Registry value name.
.PARAMETER StoredValue
Value read from the registry store.
.OUTPUTS
A Wcm.ItemRegistryValue object.
#>
function ConvertTo-WcmItemRegistryValue {
    param(
        $Location,
        [string] $Type,
        [string] $Name,
        $StoredValue
    )
    [pscustomobject][ordered]@{
        PSTypeName   = 'Wcm.ItemRegistryValue'
        Target       = $Location.Target
        Type         = $Type
        Scope        = $Location.Scope
        KeyPath      = $Location.KeyPath
        RegistryPath = $Location.RegistryPath
        Name         = $Name
        Kind         = $StoredValue.Kind.ToString()
        Value        = ConvertFrom-WcmRegistryValueData $StoredValue
    }
}

<#
.SYNOPSIS
Resolves a read location from path or item snapshot parameters.
.PARAMETER Parameters
Bound public command parameters.
.OUTPUTS
Resolved item location using the requested read scope.
#>
function Resolve-WcmItemReadLocation {
    param($Parameters)
    $item = $Parameters['InputObject']
    $target = $Parameters['Target']
    $path = $Parameters['LiteralKeyPath']
    $scope = $Parameters['Scope']
    if ($null -ne $item) {
        if ($item.PSObject.TypeNames -notcontains 'Wcm.MenuItem') { throw 'InputObject must be a Wcm.MenuItem snapshot.' }
        $target = $item.Target
        $path = $item.KeyPath
        if (-not $Parameters.ContainsKey('Scope')) { $scope = $item.Scope }
        elseif ($item.Scope -ne 'Effective' -and $scope -ne $item.Scope) {
            throw 'The requested scope conflicts with the item snapshot.'
        }
    }
    if (-not $scope) { $scope = 'Effective' }
    if (-not $path) { throw 'An existing menu item path is required.' }
    New-WcmLocation $target $scope $path $null
}

<#
.SYNOPSIS
Creates or removes an additional native registry value on a supported menu item.
.PARAMETER Action
Set or Remove.
.PARAMETER Parameters
Bound public command parameters.
.PARAMETER Caller
Public cmdlet that provides ShouldProcess support.
#>
function Invoke-WcmItemRegistryValueChange {
    param(
        [ValidateSet('Set','Remove')]
        [string] $Action,
        $Parameters,
        $Caller
    )
    $transaction = [Wcm.Storage.RegistryTransaction]::new()
    try {
        $location = Resolve-WcmSource $Parameters $transaction
        $shape = Get-WcmRequiredShape $location
        if ($Parameters.ContainsKey('InputObject') -and $shape.Type -ne $Parameters['InputObject'].Type) {
            throw "The item type at '$($location.RegistryPath)' has changed. Read the item again."
        }
        $name = $Parameters['Name']
        Assert-WcmAdditionalValueName $name
        $storedValue = $shape.AdditionalValues[$name]
        $registryData = $null
        $kind = $null
        if ($Action -eq 'Set') {
            $kind = [Enum]::Parse([Microsoft.Win32.RegistryValueKind], [string] $Parameters['Kind'], $true)
            $registryData = ConvertTo-WcmRegistryValueData $Parameters['Value'] $Parameters['Kind']
        }
        elseif ($null -eq $storedValue) {
            throw "Additional registry value '$name' does not exist on '$($location.KeyPath)'."
        }

        $description = if ($Action -eq 'Set') { 'Set additional registry value' } else { 'Remove additional registry value' }
        if (-not $Caller.ShouldProcess("$($location.RegistryPath) [$name]", $description)) { return }
        if ($Action -eq 'Set') {
            $location.Store.Set($location.Path, $name, $registryData, $kind)
        }
        else {
            $location.Store.Clear($location.Path, $name)
        }
        $transaction.Commit()

        if ($Action -eq 'Set') {
            $readLocation = New-WcmLocation $location.Target $location.Scope $location.KeyPath $null
            $updated = $readLocation.Store.Read($readLocation.Path).Values[$name]
            ConvertTo-WcmItemRegistryValue $readLocation $shape.Type $name $updated
        }
    }
    finally {
        $transaction.Dispose()
    }
}
