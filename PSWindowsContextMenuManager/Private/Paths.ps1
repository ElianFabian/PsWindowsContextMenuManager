<#
.SYNOPSIS
Validates and normalizes a caller-supplied logical menu path.
.PARAMETER Path
Path containing literal key segments separated by slash or backslash.
.OUTPUTS
Normalized backslash-separated path.
#>
function ConvertTo-WcmLogicalPath {
    param([string] $Path)
    $segments = $Path.Replace('/', '\').Split('\')
    foreach ($segment in $segments) {
        if ([string]::IsNullOrWhiteSpace($segment) -or $segment -in '.', '..' -or
            $segment.Length -gt 255 -or $segment -match '[\x00-\x1f]') {
            throw "Invalid literal menu path '$Path'. Use nonempty key segments separated by a slash."
        }
    }
    $segments -join '\'
}

<#
.SYNOPSIS
Opens Registry Editor at a registry path using its per-user LastKey setting.
.PARAMETER Path
Validated physical registry path without the PowerShell Registry provider prefix.
#>
function Open-WcmRegistryEditor {
    param([string] $Path)
    $validHives = 'HKEY_CLASSES_ROOT','HKEY_CURRENT_CONFIG','HKEY_CURRENT_USER','HKEY_LOCAL_MACHINE','HKEY_USERS'
    $hive = $Path.Split('\')[0]
    if ($hive -notin $validHives) {
        throw 'The registry path must begin with a supported HKEY root.'
    }

    $regedit = Get-Command regedit.exe -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if (-not $regedit) { throw 'Registry Editor (regedit.exe) was not found.' }

    $settingsPath = 'Software\Microsoft\Windows\CurrentVersion\Applets\Regedit'
    $settings = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($settingsPath)
    if (-not $settings) { throw 'Could not open Regedit user settings.' }

    try {
        $settings.SetValue(
            'LastKey',
            "Computer\$Path",
            [Microsoft.Win32.RegistryValueKind]::String
        )
        $settings.Flush()
    }
    finally {
        $settings.Dispose()
    }

    Start-Process -FilePath $regedit.Source -ArgumentList '/m' | Out-Null
}

<#
.SYNOPSIS
Returns the parent logical path for an item path.
.PARAMETER Path
Logical item path.
.OUTPUTS
Parent path, or an empty string for a root item.
#>
function Get-WcmParentPath {
    param([string] $Path)
    $index = $Path.LastIndexOf('\')
    if ($index -lt 0) { return '' }
    $Path.Substring(0, $index)
}

<#
.SYNOPSIS
Resolves a logical target, scope, and key path to a registry store location.
.PARAMETER Target
Explorer target such as File or Desktop.
.PARAMETER Scope
Registry scope to use.
.PARAMETER KeyPath
Logical path beneath the target.
.PARAMETER Transaction
Optional transaction shared with a mutation.
.OUTPUTS
Resolved target, path, registry path, and store.
#>
function New-WcmLocation {
    param([string] $Target, [string] $Scope, [string] $KeyPath, $Transaction)
    if (-not $script:classes.ContainsKey($Target) -or -not $script:stores.ContainsKey($Scope)) {
        throw "Unknown menu target '$Target' or scope '$Scope'."
    }
    $store = $script:stores[$Scope]
    $class = $script:classes[$Target]
    $path = $class
    if ($KeyPath) {
        $KeyPath = ConvertTo-WcmLogicalPath $KeyPath
        $path = $class + '\shell\' + $KeyPath.Replace('\', '\shell\')
    }
    $physical = $store.Name
    if ($store.Anchor) { $physical += '\' + $store.Anchor }
    [pscustomobject]@{
        Target = $Target
        Scope = $Scope
        KeyPath = $KeyPath
        Path = $path
        RegistryPath = "Registry::$physical\$path"
        Store = [Wcm.Storage.RegistryStore]::new($store.Hive, $store.Anchor, $Transaction)
    }
}

<#
.SYNOPSIS
Appends one key segment to a validated logical parent path.
.PARAMETER Parent
Logical parent path, or empty for a root item.
.PARAMETER Key
Single child key segment.
.OUTPUTS
Joined logical path.
#>
function Join-WcmLogicalPath {
    param([string] $Parent, [string] $Key)
    if (-not $Key -or $Key -match '[/\\]') { throw "Expected a single key segment: '$Key'." }
    $keySegment = ConvertTo-WcmLogicalPath $Key
    if ($Parent) { return "$(ConvertTo-WcmLogicalPath $Parent)\$keySegment" }
    $keySegment
}

<#
.SYNOPSIS
Resolves path or pipeline-object input to a physical mutation location.
.PARAMETER Parameters
Bound public command parameters.
.PARAMETER Transaction
Transaction used to disambiguate effective-view snapshots.
.OUTPUTS
Resolved physical location for the item being changed.
#>
function Resolve-WcmSource {
    param($Parameters, $Transaction)
    $item = $Parameters['InputObject']
    $target = $Parameters['Target']
    $path = $Parameters['LiteralKeyPath']
    $scope = $Parameters['Scope']
    if ($null -ne $item) {
        $target = $item.Target
        $path = $item.KeyPath
        if (-not $path -or -not $script:stores.ContainsKey([string]$item.Scope)) { throw 'Invalid item snapshot.' }
        if ($item.Scope -eq 'Effective' -and -not $scope) {
            $machine = New-WcmLocation $target LocalMachine $path $Transaction
            if ($null -ne $machine.Store.Read($machine.Path)) {
                throw "Select a physical -Scope to change '$path' from the effective view."
            }
            $scope = 'CurrentUser'
        }
        elseif ($item.Scope -ne 'Effective') {
            if ($scope -and $scope -ne $item.Scope) { throw 'The requested scope conflicts with the item snapshot.' }
            $scope = $item.Scope
        }
    }
    if (-not $path) {
        throw 'An existing menu item path is required.'
    }
    if (-not $scope) { $scope = 'CurrentUser' }
    if ($scope -notin 'CurrentUser','LocalMachine') { throw 'Choose a physical registry scope for a mutation.' }
    New-WcmLocation $target $scope $path $Transaction
}
