<#
.SYNOPSIS
Reads and validates the module-owned JSON metadata value.
.PARAMETER Json
Serialized metadata stored on a menu verb.
.OUTPUTS
Hashtable of string metadata entries.
#>
function Read-WcmMetadata {
    param([string] $Json)
    $result = @{}
    # The JSON-to-XML reader is available on both Windows PowerShell and modern .NET.
    # It preserves date-like strings and exposes duplicate keys before dictionary insertion.
    $reader = [System.Runtime.Serialization.Json.JsonReaderWriterFactory]::CreateJsonReader(
        [Text.Encoding]::UTF8.GetBytes($Json), [Xml.XmlDictionaryReaderQuotas]::Max)
    try {
        $xml = [xml]::new()
        $xml.PreserveWhitespace = $true
        $xml.Load($reader)
        $root = $xml.DocumentElement
        if ($root.GetAttribute('type') -ne 'object') { throw 'Expected a JSON object.' }
        foreach ($node in $root.ChildNodes) {
            $name = $node.LocalName
            if ($node.HasAttribute('item')) { $name = $node.GetAttribute('item') }
            if ($node.GetAttribute('type') -ne 'string' -or [string]::IsNullOrWhiteSpace($name) -or $result.ContainsKey($name)) {
                throw 'Expected unique nonempty keys and string values.'
            }
            $result.Add($name, $node.InnerText)
        }
    }
    catch {
        throw "Invalid menu metadata: $_"
    }
    finally {
        $reader.Dispose()
    }
    $result
}

<#
.SYNOPSIS
Classifies a registry key as a supported command or group.
.PARAMETER Store
Registry store used for transactional reads.
.PARAMETER Path
Physical path relative to the store anchor.
.PARAMETER KeyPath
Logical item path used to validate root-only fields.
.OUTPUTS
A supported shape, or null when the key uses an unsupported format.
#>
function Get-WcmShape {
    param($Store, [string] $Path, [string] $KeyPath)
    $node = $Store.Read($Path)
    if ($null -eq $node -or $node.Children.Length -ne 1) { return }
    $values = $node.Values
    $structure = $node.Children[0]
    $allowed = @('Icon', $script:metadataName, 'AppliesTo')
    if (-not $KeyPath.Contains('\')) { $allowed += 'Extended','Position' }
    switch ($structure) {
        'command' { $type = 'Command'; $label = ''; $allowed += '' }
        'shell'   { $type = 'Group'; $label = 'MUIVerb'; $allowed += 'MUIVerb','SubCommands' }
        default   { return }
    }
    if ($type -eq 'Command') { $allowed += 'MultiSelectModel','HasLUAShield' }
    $reserved = Get-WcmReservedRegistryValueNames
    $additionalValues = @{}
    foreach ($entry in $values.GetEnumerator()) {
        if ($entry.Key -in $reserved) {
            if ($entry.Key -notin $allowed -or $entry.Value.Kind -notin 'String','ExpandString') { return }
        }
        elseif ($entry.Value.Kind -notin 'String','ExpandString','Binary','DWord','QWord','MultiString') {
            return
        }
        else {
            $additionalValues[$entry.Key] = $entry.Value
        }
    }
    if ($values.ContainsKey('AppliesTo') -and $values['AppliesTo'].Kind -ne 'String') { return }
    if ($values.ContainsKey('HasLUAShield') -and
        ($values['HasLUAShield'].Kind -ne 'String' -or $values['HasLUAShield'].Data -ne '')) { return }
    if (-not $values.ContainsKey($label) -or [string]::IsNullOrWhiteSpace($values[$label].Data)) { return }
    if ($values.ContainsKey('Position') -and $values['Position'].Data -notin 'Top','Bottom') { return }
    if ($values.ContainsKey('Extended') -and ($values['Extended'].Kind -ne 'String' -or $values['Extended'].Data -ne '')) { return }
    if ($values.ContainsKey('MultiSelectModel') -and
        ($values['MultiSelectModel'].Kind -ne 'String' -or $values['MultiSelectModel'].Data -notin 'Single','Player','Document')) { return }
    $body = $Store.Read("$Path\$structure")
    if ($null -eq $body) { return }
    if ($type -eq 'Command') {
        if ($body.Children.Length -or $body.Values.get_Count() -ne 1 -or -not $body.Values.ContainsKey('')) { return }
        $command = $body.Values['']
        if ($command.Kind -notin 'String','ExpandString' -or [string]::IsNullOrWhiteSpace($command.Data)) { return }
    }
    elseif (-not $values.ContainsKey('SubCommands') -or $values['SubCommands'].Kind -ne 'String' -or
        $values['SubCommands'].Data -ne '' -or $body.Values.get_Count()) {
        return
    }
    $metadata = @{}
    if ($values.ContainsKey($script:metadataName)) {
        if ($values[$script:metadataName].Kind -ne 'String') { return }
        $metadata = Read-WcmMetadata $values[$script:metadataName].Data
    }
    [pscustomobject]@{
        Type     = $type
        Label    = $label
        Node     = $node
        Body     = $body
        Metadata = $metadata
        AdditionalValues = $additionalValues
    }
}

<#
.SYNOPSIS
Classifies each key in a logical path and returns its final supported shape.
.PARAMETER Location
Resolved item location to inspect.
.OUTPUTS
The final supported shape, or null when the path is unsupported.
#>
function Find-WcmShape {
    param($Location)
    $currentPath = $script:classes[$Location.Target]
    $logical = ''
    foreach ($part in $Location.KeyPath.Split('\')) {
        $currentPath += "\shell\$part"
        $logical = Join-WcmLogicalPath $logical $part
        $shape = Get-WcmShape $Location.Store $currentPath $logical
        if (-not $shape -or ($logical -ne $Location.KeyPath -and $shape.Type -ne 'Group')) { return }
    }
    $shape
}

<#
.SYNOPSIS
Returns the supported shape at a location or throws when none exists.
.PARAMETER Location
Resolved item location to inspect.
.OUTPUTS
Supported command or group shape.
#>
function Get-WcmRequiredShape {
    param($Location)
    $shape = Find-WcmShape $Location
    if (-not $shape) { throw "No supported menu item at '$($Location.RegistryPath)'." }
    $shape
}

<#
.SYNOPSIS
Finds supported child items directly under a group.
.PARAMETER Location
Location of the parent group.
.PARAMETER Body
Validated shell subkey holding child item keys.
.OUTPUTS
Logical child paths with their classified shapes.
#>
function Get-WcmChildShapes {
    param(
        $Location,
        $Body
    )
    foreach ($child in $Body.Children) {
        if ($child -match '[/\\\x00-\x1f]' -or $child -in '.','..' -or [string]::IsNullOrWhiteSpace($child)) { continue }
        $keyPath = Join-WcmLogicalPath $Location.KeyPath $child
        $path = "$($Location.Path)\shell\$child"
        $shape = Get-WcmShape $Location.Store $path $keyPath
        if ($shape) {
            [pscustomobject]@{
                KeyPath = $keyPath
                Shape   = $shape
            }
        }
    }
}

<#
.SYNOPSIS
Builds the public snapshot from a classified registry item.
.PARAMETER Location
Resolved target, scope, path, and registry store.
.PARAMETER Shape
Previously validated item shape.
.OUTPUTS
Wcm.MenuItem snapshot.
#>
function ConvertTo-WcmItem {
    param($Location, $Shape)
    $values = $Shape.Node.Values
    $item = [ordered]@{
        PSTypeName    = 'Wcm.MenuItem'
        Target        = $Location.Target
        Type          = $Shape.Type
        Key           = $Location.KeyPath.Split('\')[-1]
        KeyPath       = $Location.KeyPath
        ParentKeyPath = Get-WcmParentPath $Location.KeyPath
        Name          = $values[$Shape.Label].Data
        Scope         = $Location.Scope
        RegistryPath  = $Location.RegistryPath
        IconPath      = $values['Icon'].Data
        Position      = $values['Position'].Data
        AppliesTo     = $values['AppliesTo'].Data
        ShowUacShield = $Shape.Type -eq 'Command' -and $values.ContainsKey('HasLUAShield')
        SelectionMode = if ($Shape.Type -eq 'Command' -and $values.ContainsKey('MultiSelectModel')) {
            switch ($values['MultiSelectModel'].Data) {
                'Single' { 'Single' }
                'Player' { 'Batch' }
                'Document' { 'PerItem' }
            }
        }
        else {
            $null
        }
        IsExtended    = $values.ContainsKey('Extended')
        Metadata      = $Shape.Metadata
    }
    if ($Shape.Type -eq 'Command') { $item.Command = $Shape.Body.Values[''].Data }
    else { $item.ChildCount = @(Get-WcmChildShapes $Location $Shape.Body).Count }
    [pscustomobject]$item
}

<#
.SYNOPSIS
Returns child item snapshots to the requested recursion depth.
.PARAMETER Location
Parent group location.
.PARAMETER Body
Validated group shell key.
.PARAMETER Levels
Remaining recursion depth.
.OUTPUTS
Supported child snapshots, including descendants when requested.
#>
function Get-WcmChildren {
    param(
        $Location,
        $Body,
        [long] $Levels
    )
    foreach ($child in Get-WcmChildShapes $Location $Body) {
        $loc = New-WcmLocation $Location.Target $Location.Scope $child.KeyPath
        ConvertTo-WcmItem $loc $child.Shape
        if ($Levels -gt 0 -and $child.Shape.Type -eq 'Group') {
            Get-WcmChildren $loc $child.Shape.Body ($Levels - 1)
        }
    }
}
