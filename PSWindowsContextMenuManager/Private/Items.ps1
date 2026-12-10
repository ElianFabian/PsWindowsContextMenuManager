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
    } catch { throw "Invalid menu metadata: $_" }
    finally { $reader.Dispose() }
    $result
}

function Get-WcmShape {
    param($Store, [string] $Path, [string] $KeyPath)
    $node = $Store.Read($Path)
    if ($null -eq $node -or $node.Children.Length -ne 1) { return }
    $values = $node.Values
    $structure = $node.Children[0]
    $allowed = @('Icon', $script:metadataName)
    if (!$KeyPath.Contains('\')) { $allowed += 'Extended','Position' }
    switch ($structure) {
        'command' { $type = 'Command'; $label = ''; $allowed += '' }
        'shell'   { $type = 'Group'; $label = 'MUIVerb'; $allowed += 'MUIVerb','SubCommands' }
        default   { return }
    }
    foreach ($entry in $values.GetEnumerator()) {
        if ($entry.Key -notin $allowed -or $entry.Value.Kind -notin 'String','ExpandString') { return }
    }
    if (!$values.ContainsKey($label) -or [string]::IsNullOrWhiteSpace($values[$label].Data)) { return }
    if ($values.ContainsKey('Position') -and $values['Position'].Data -notin 'Top','Bottom') { return }
    if ($values.ContainsKey('Extended') -and ($values['Extended'].Kind -ne 'String' -or $values['Extended'].Data -ne '')) { return }
    $body = $Store.Read("$Path\$structure")
    if ($null -eq $body) { return }
    if ($type -eq 'Command') {
        if ($body.Children.Length -or $body.Values.get_Count() -ne 1 -or !$body.Values.ContainsKey('')) { return }
        $command = $body.Values['']
        if ($command.Kind -notin 'String','ExpandString' -or [string]::IsNullOrWhiteSpace($command.Data)) { return }
    } elseif (!$values.ContainsKey('SubCommands') -or $values['SubCommands'].Kind -ne 'String' -or
              $values['SubCommands'].Data -ne '' -or $body.Values.get_Count()) { return }
    $metadata = @{}
    if ($values.ContainsKey($script:metadataName)) {
        if ($values[$script:metadataName].Kind -ne 'String') { return }
        $metadata = Read-WcmMetadata $values[$script:metadataName].Data
    }
    [pscustomobject]@{ Type = $type; Label = $label; Node = $node; Body = $body; Metadata = $metadata }
}

function Find-WcmShape {
    param($Location)
    $currentPath = $script:classes[$Location.Target]
    $logical = ''
    foreach ($part in $Location.KeyPath.Split('\')) {
        $currentPath += "\shell\$part"
        $logical = Join-WcmLogicalPath $logical $part
        $shape = Get-WcmShape $Location.Store $currentPath $logical
        if (!$shape -or ($logical -ne $Location.KeyPath -and $shape.Type -ne 'Group')) { return }
    }
    $shape
}

function Get-WcmRequiredShape {
    param($Location)
    $shape = Find-WcmShape $Location
    if (!$shape) { throw "No supported menu item at '$($Location.RegistryPath)'." }
    $shape
}

function Get-WcmChildShapes {
    param($Location, $Body)
    foreach ($child in $Body.Children) {
        if ($child -match '[/\\\x00-\x1f]' -or $child -in '.','..' -or [string]::IsNullOrWhiteSpace($child)) { continue }
        $keyPath = Join-WcmLogicalPath $Location.KeyPath $child
        $path = "$($Location.Path)\shell\$child"
        $shape = Get-WcmShape $Location.Store $path $keyPath
        if ($shape) { [pscustomobject]@{ KeyPath = $keyPath; Shape = $shape } }
    }
}

function ConvertTo-WcmItem {
    param($Location, $Shape)
    $values = $Shape.Node.Values
    $item = [ordered]@{
        PSTypeName = 'Wcm.MenuItem'
        Target = $Location.Target
        Type = $Shape.Type
        Key = $Location.KeyPath.Split('\')[-1]
        KeyPath = $Location.KeyPath
        ParentKeyPath = Get-WcmParentPath $Location.KeyPath
        Name = $values[$Shape.Label].Data
        Scope = $Location.Scope
        RegistryPath = $Location.RegistryPath
        IconPath = $values['Icon'].Data
        Position = $values['Position'].Data
        IsExtended = $values.ContainsKey('Extended')
        Metadata = $Shape.Metadata
    }
    if ($Shape.Type -eq 'Command') { $item.Command = $Shape.Body.Values[''].Data }
    else { $item.ChildCount = @(Get-WcmChildShapes $Location $Shape.Body).Count }
    [pscustomobject]$item
}

function Get-WcmChildren {
    param($Location, $Body, [long] $Levels)
    foreach ($child in Get-WcmChildShapes $Location $Body) {
        $loc = New-WcmLocation $Location.Target $Location.Scope $child.KeyPath
        ConvertTo-WcmItem $loc $child.Shape
        if ($Levels -gt 0 -and $child.Shape.Type -eq 'Group') {
            Get-WcmChildren $loc $child.Shape.Body ($Levels - 1)
        }
    }
}
