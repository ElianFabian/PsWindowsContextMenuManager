# Adapters between the cmdlets and the Wcm.Windows .NET API. Domain rules live in the
# .NET library; this file only binds PowerShell parameters, objects and ShouldProcess to it.

<#
.SYNOPSIS
Returns the registry root for each scope, as configured in $script:stores.
#>
function Get-WcmRegistryRoots {
    foreach ($scope in 'Effective', 'CurrentUser', 'LocalMachine') {
        $store = $script:stores[$scope]
        [Wcm.Windows.MenuRegistryRoot]::new([Microsoft.Win32.RegistryHive] $store.Hive, $store.Anchor)
    }
}

<#
.SYNOPSIS
Creates the .NET reader for the module's registry roots.
#>
function New-WcmReader {
    $roots = @(Get-WcmRegistryRoots)
    [Wcm.Windows.ContextMenuReader]::new($roots[0], $roots[1], $roots[2])
}

<#
.SYNOPSIS
Creates the .NET editor for the module's registry roots.
#>
function New-WcmEditor {
    $roots = @(Get-WcmRegistryRoots)
    [Wcm.Windows.ContextMenuEditor]::new($roots[0], $roots[1], $roots[2])
}

<#
.SYNOPSIS
Runs a .NET API call and reports its exception without PowerShell's method-call wrapper.
.PARAMETER Script
Script block that calls the API.
#>
function Invoke-WcmApi {
    param([scriptblock] $Script)
    try { & $Script }
    catch [System.Management.Automation.MethodInvocationException] {
        if ($_.Exception.InnerException) { throw $_.Exception.InnerException }
        throw
    }
}

<#
.SYNOPSIS
Commits a prepared change after ShouldProcess approves it.
.PARAMETER Prepare
Script block that returns a Wcm.Windows.PendingMenuChange.
.PARAMETER Caller
The cmdlet's $PSCmdlet.
.OUTPUTS
The change's result, or nothing when ShouldProcess declines it.
#>
function Invoke-WcmPendingChange {
    param(
        [scriptblock] $Prepare,
        $Caller
    )
    $pending = Invoke-WcmApi $Prepare
    try {
        if (-not $Caller.ShouldProcess($pending.Target, $pending.Action)) { return }
        Invoke-WcmApi { $pending.Commit() }
    }
    finally {
        $pending.Dispose()
    }
}

<#
.SYNOPSIS
Returns the base object of a parameter value, without PowerShell's wrapper.
#>
function Get-WcmBaseObject {
    param([AllowNull()] $Value)
    if ($null -eq $Value) { return $null }
    , $Value.psobject.BaseObject
}

<#
.SYNOPSIS
Builds the public snapshot of a Wcm.Windows.ContextMenuItem.
#>
function ConvertTo-WcmItem {
    param([Wcm.Windows.ContextMenuItem] $Item)
    $snapshot = [ordered]@{
        PSTypeName    = 'Wcm.MenuItem'
        Target        = $Item.Target.ToString()
        Type          = $Item.Type.ToString()
        Key           = $Item.Key
        KeyPath       = $Item.KeyPath
        ParentKeyPath = $Item.ParentKeyPath
        Name          = $Item.Name
        Scope         = $Item.Scope.ToString()
        RegistryPath  = $Item.RegistryPath
        IconPath      = $Item.IconPath
        Position      = $Item.Position
        AppliesTo     = $Item.AppliesTo
        ShowUacShield = $Item.ShowUacShield
        SelectionMode = if ($null -ne $Item.SelectionMode) { $Item.SelectionMode.ToString() } else { $null }
        IsExtended    = $Item.IsExtended
    }
    if ($Item.Type -eq 'Command') { $snapshot.Command = $Item.Command }
    else { $snapshot.ChildCount = $Item.ChildCount }
    [pscustomobject]$snapshot
}

<#
.SYNOPSIS
Builds the public snapshot of a Wcm.Windows.MenuItemRegistryValue.
#>
function ConvertTo-WcmItemRegistryValue {
    param([Wcm.Windows.MenuItemRegistryValue] $Value)
    [pscustomobject][ordered]@{
        PSTypeName   = 'Wcm.ItemRegistryValue'
        Target       = $Value.Target.ToString()
        Type         = $Value.Type.ToString()
        Scope        = $Value.Scope.ToString()
        KeyPath      = $Value.KeyPath
        RegistryPath = $Value.RegistryPath
        Name         = $Value.Name
        Kind         = $Value.Kind.ToString()
        Value        = $Value.Value
    }
}

<#
.SYNOPSIS
Reconciles -Target/-LiteralKeyPath/-Scope with a piped Wcm.MenuItem snapshot.
.PARAMETER Parameters
Bound cmdlet parameters.
.PARAMETER DefaultScope
Scope used when neither -Scope nor a snapshot gives one.
.OUTPUTS
Target, KeyPath, Scope and the snapshot's ExpectedType (or null).
#>
function Resolve-WcmItemReference {
    param(
        $Parameters,
        [string] $DefaultScope
    )
    $item = $Parameters['InputObject']
    $target = $Parameters['Target']
    $path = $Parameters['LiteralKeyPath']
    $scope = $Parameters['Scope']
    $expectedType = $null
    if ($null -ne $item) {
        if ($item.PSObject.TypeNames -notcontains 'Wcm.MenuItem') { throw 'InputObject must be a Wcm.MenuItem snapshot.' }
        if (-not $item.KeyPath -or $item.Scope -notin 'Effective', 'CurrentUser', 'LocalMachine') { throw 'Invalid item snapshot.' }
        $target = $item.Target
        $path = $item.KeyPath
        $expectedType = $item.Type
        if ($item.Scope -ne 'Effective') {
            if ($scope -and $scope -ne $item.Scope) { throw 'The requested scope conflicts with the item snapshot.' }
            $scope = $item.Scope
        }
        elseif (-not $scope) {
            # The editor resolves an effective snapshot to the physical registration.
            $scope = 'Effective'
        }
    }
    if (-not $path) { throw 'An existing menu item path is required.' }
    if (-not $scope) { $scope = $DefaultScope }
    [pscustomobject]@{
        Target       = [Wcm.Windows.MenuTarget] $target
        KeyPath      = $path
        Scope        = [Wcm.Windows.MenuScope] $scope
        ExpectedType = if ($expectedType) { [Wcm.Windows.MenuItemType] $expectedType } else { $null }
    }
}

<#
.SYNOPSIS
Converts the bound property parameters of New-WcmItem or Set-WcmItemProperty.
.OUTPUTS
Wcm.Windows.MenuItemChanges with only the bound properties assigned.
#>
function New-WcmItemChanges {
    param($Parameters)
    $changes = [Wcm.Windows.MenuItemChanges]::new()
    if ($Parameters.ContainsKey('Name')) { $changes.Name = $Parameters['Name'] }
    if ($Parameters.ContainsKey('Command')) { $changes.Command = $Parameters['Command'] }
    if ($Parameters.ContainsKey('IconPath')) { $changes.IconPath = $Parameters['IconPath'] }
    if ($Parameters.ContainsKey('Position')) {
        $changes.Position = if ($Parameters['Position']) { [Wcm.Windows.MenuPosition] $Parameters['Position'] } else { $null }
    }
    if ($Parameters.ContainsKey('Extended')) { $changes.Extended = [bool] $Parameters['Extended'] }
    if ($Parameters.ContainsKey('SelectionMode')) {
        $changes.SelectionMode = if ($Parameters['SelectionMode']) { [Wcm.Windows.MenuSelectionMode] $Parameters['SelectionMode'] } else { $null }
    }
    if ($Parameters.ContainsKey('AppliesTo')) {
        $condition = Get-WcmBaseObject $Parameters['AppliesTo']
        if ($null -ne $condition -and $condition -isnot [Wcm.Windows.MenuCondition]) {
            throw 'AppliesTo must be created with New-WcmCondition.'
        }
        $changes.AppliesTo = $condition
    }
    if ($Parameters.ContainsKey('ShowUacShield')) { $changes.ShowUacShield = [bool] $Parameters['ShowUacShield'] }
    $changes
}

<#
.SYNOPSIS
Opens Registry Editor at a registry path. A function so tests can replace it.
#>
function Open-WcmRegistryEditor {
    param([string] $Path)
    Invoke-WcmApi { [Wcm.Windows.RegistryEditorLauncher]::Open($Path) }
}
