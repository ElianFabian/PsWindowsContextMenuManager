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

function Open-WcmRegistryEditor {
    param([string] $Path)
    $helper = Get-Command regjump.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (!$helper) { throw 'Install Sysinternals RegJump and place regjump.exe on PATH to use Registry Editor navigation.' }
    & $helper.Source $Path | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "RegJump exited with code $LASTEXITCODE." }
}

function Get-WcmParentPath {
    param([string] $Path)
    $index = $Path.LastIndexOf('\')
    if ($index -lt 0) { return '' }
    $Path.Substring(0, $index)
}

function New-WcmLocation {
    param([string] $Target, [string] $Scope, [string] $KeyPath, $Transaction)
    if (!$script:classes.ContainsKey($Target) -or !$script:stores.ContainsKey($Scope)) {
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

function Join-WcmLogicalPath {
    param([string] $Parent, [string] $Key)
    if (!$Key -or $Key -match '[/\\]') { throw "Expected a single key segment: '$Key'." }
    $keySegment = ConvertTo-WcmLogicalPath $Key
    if ($Parent) { return "$(ConvertTo-WcmLogicalPath $Parent)\$keySegment" }
    $keySegment
}

function Resolve-WcmSource {
    param($Parameters, $Transaction)
    $item = $Parameters['InputObject']
    $target = $Parameters['Target']
    $path = $Parameters['LiteralKeyPath']
    $scope = $Parameters['Scope']
    if ($null -ne $item) {
        $target = $item.Target
        $path = $item.KeyPath
        if (!$path -or !$script:stores.ContainsKey([string]$item.Scope)) { throw 'Invalid item snapshot.' }
        if ($item.Scope -eq 'Effective' -and !$scope) {
            $machine = New-WcmLocation $target LocalMachine $path $Transaction
            if ($null -ne $machine.Store.Read($machine.Path)) {
                throw "Select a physical -Scope to change '$path' from the effective view."
            }
            $scope = 'CurrentUser'
        } elseif ($item.Scope -ne 'Effective') {
            if ($scope -and $scope -ne $item.Scope) { throw 'The requested scope conflicts with the item snapshot.' }
            $scope = $item.Scope
        }
    }
    if (!$path) { throw 'An existing menu item path is required.' }
    if (!$scope) { $scope = 'CurrentUser' }
    if ($scope -notin 'CurrentUser','LocalMachine') { throw 'Choose a physical registry scope for a mutation.' }
    New-WcmLocation $target $scope $path $Transaction
}
