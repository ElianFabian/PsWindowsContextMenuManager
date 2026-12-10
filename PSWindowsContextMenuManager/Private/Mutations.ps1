function Assert-WcmParent {
    param($Location, $Transaction)
    $parent = Get-WcmParentPath $Location.KeyPath
    if ($parent) {
        $loc = New-WcmLocation $Location.Target $Location.Scope $parent $Transaction
        $shape = Get-WcmRequiredShape $loc
        if ($shape.Type -ne 'Group') { throw "Parent '$parent' must be a supported group." }
    }
}

function Get-WcmFieldChanges {
    param($Location, [string] $Type, $Options, $Metadata, $Existing)
    $path = $Location.Path
    $rootOnly = $Options.ContainsKey('Extended') -or $Options.ContainsKey('Position')
    if ($rootOnly -and $Location.KeyPath.Contains('\')) { throw 'Extended and Position apply only to root items.' }
    if ($Options.ContainsKey('Command') -and $Type -ne 'Command') { throw 'Only command items accept command text.' }
    $label = ''
    if ($Type -eq 'Group') { $label = 'MUIVerb' }
    foreach ($field in @('Name','Command','IconPath','Position','Extended')) {
        if (!$Options.ContainsKey($field)) { continue }
        $dest = $path
        $name = $field
        $value = $Options[$field]
        $kind = [Microsoft.Win32.RegistryValueKind]::String
        switch ($field) {
            Name { $name = $label }
            Command { $dest += '\command'; $name = '' }
            IconPath { $name = 'Icon' }
            Extended { if ($value) { $value = '' } else { $value = $null } }
        }
        if ($field -in 'Command','Name' -and [string]::IsNullOrWhiteSpace($value)) { throw "$field must contain text." }
        if ($null -ne $value -and ([string]$value).Contains([char]0)) { throw "$field contains a null character." }
        if ($null -eq $value -or ($field -in 'IconPath','Position' -and $value -eq '')) {
            [pscustomobject]@{ Path=$dest; Name=$name; Value=$null; Kind=$kind }
        } else {
            if ($Existing) {
                $values = $Existing.Node.Values
                if ($field -eq 'Command') { $values = $Existing.Body.Values }
                if ($values.ContainsKey($name)) { $kind = $values[$name].Kind }
            }
            [pscustomobject]@{ Path=$dest; Name=$name; Value=[string]$value; Kind=$kind }
        }
    }
    if ($Options.ContainsKey('Metadata') -or $Options.ContainsKey('RemoveMetadataKey')) {
        $updates = $Options['Metadata']
        if ($null -eq $updates) { $updates = @{} }
        foreach ($entry in $updates.GetEnumerator()) {
            if ($entry.Key -isnot [string] -or [string]::IsNullOrWhiteSpace($entry.Key) -or $entry.Value -isnot [string]) {
                throw 'Metadata requires nonempty string keys and string values.'
            }
            if ($entry.Key -in $Options['RemoveMetadataKey']) { throw "Metadata key '$($entry.Key)' was both set and removed." }
            $Metadata[$entry.Key] = $entry.Value
        }
        foreach ($key in $Options['RemoveMetadataKey']) { $Metadata.Remove($key) }
        $json = $null
        if ($Metadata.psbase.Count) { $json = ConvertTo-Json -InputObject $Metadata -Compress }
        [pscustomobject]@{ Path=$path; Name=$script:metadataName; Value=$json; Kind='String' }
    }
}

function Write-WcmFields {
    param($Store, $Changes)
    foreach ($change in $Changes) {
        if ($null -eq $change.Value) { $Store.Clear($change.Path, $change.Name) }
        else { $Store.Set($change.Path, $change.Name, $change.Value, $change.Kind) }
    }
}

function Get-WcmTree {
    param($Location, $Shape, $Transaction)
    $children = @()
    if ($Shape.Type -eq 'Group') {
        $children = @(foreach ($key in $Shape.Body.Children) {
            $path = Join-WcmLogicalPath $Location.KeyPath $key
            $child = New-WcmLocation $Location.Target $Location.Scope $path $Transaction
            $childShape = Get-WcmShape $child.Store $child.Path $path
            if (!$childShape) { throw "Unsupported child at '$($child.RegistryPath)'. The operation was cancelled." }
            Get-WcmTree $child $childShape $Transaction
        })
    }
    [pscustomobject]@{ Location = $Location; Shape = $Shape; Children = $children }
}

function Copy-WcmTree {
    param($Tree, $Destination, $Transaction)
    $store = $Destination.Store
    $path = $Destination.Path
    $store.Create($path, $true)
    foreach ($entry in $Tree.Shape.Node.Values.GetEnumerator()) {
        $store.Set($path, $entry.Key, $entry.Value.Data, $entry.Value.Kind)
    }
    $body = $Tree.Shape.Node.Children[0]
    $store.Create("$path\$body", $true)
    foreach ($entry in $Tree.Shape.Body.Values.GetEnumerator()) {
        $store.Set("$path\$body", $entry.Key, $entry.Value.Data, $entry.Value.Kind)
    }
    foreach ($child in $Tree.Children) {
        $key = $child.Location.KeyPath.Split('\')[-1]
        $childPath = Join-WcmLogicalPath $Destination.KeyPath $key
        $childDest = New-WcmLocation $Destination.Target $Destination.Scope $childPath $Transaction
        Copy-WcmTree $child $childDest $Transaction
    }
}

function Remove-WcmTree {
    param($Tree)
    foreach ($child in $Tree.Children) { Remove-WcmTree $child }
    $loc = $Tree.Location
    $loc.Store.DeleteLeaf("$($loc.Path)\$($Tree.Shape.Node.Children[0])")
    $loc.Store.DeleteLeaf($loc.Path)
}

function Assert-WcmTreeSnapshot {
    param($Tree, $Destination)
    foreach ($part in @('', $Tree.Shape.Node.Children[0])) {
        $path = $Destination.Path
        $expected = $Tree.Shape.Node
        if ($part) { $path += "\$part"; $expected = $Tree.Shape.Body }
        $actual = $Destination.Store.Read($path)
        if (!$actual -or $actual.Values.get_Count() -ne $expected.Values.get_Count() -or
            $actual.Children.Length -ne $expected.Children.Length) { throw "Menu tree verification failed at '$path'." }
        foreach ($entry in $expected.Values.GetEnumerator()) {
            $copied = $actual.Values[$entry.Key]
            if (!$copied -or $copied.Kind -ne $entry.Value.Kind -or
                ![string]::Equals($copied.Data, $entry.Value.Data, [StringComparison]::Ordinal)) {
                throw "Menu tree verification failed for '$($entry.Key)' at '$path'."
            }
        }
    }
    foreach ($child in $Tree.Children) {
        $key = $child.Location.KeyPath.Split('\')[-1]
        Assert-WcmTreeSnapshot $child ([pscustomobject]@{ Store=$Destination.Store; Path="$($Destination.Path)\shell\$key" })
    }
}

function Invoke-WcmChange {
    param([string] $Action, $Options, $Caller)
    $tx = [Wcm.Storage.RegistryTransaction]::new()
    try {
        $resultLocation = $null
        if ($Action -eq 'New') {
            $scope = $Options['Scope']
            if (!$scope) { $scope = 'CurrentUser' }
            $type = $Options['Type']
            if (!$type) { $type = 'Command' }
            if ($type -eq 'Command' -and [string]::IsNullOrWhiteSpace($Options['Command'])) { throw 'A command line is required.' }
            $keyPath = Join-WcmLogicalPath $Options['ParentLiteralKeyPath'] $Options['Key']
            $loc = New-WcmLocation $Options['Target'] $scope $keyPath $tx
            Assert-WcmParent $loc $tx
            if ($loc.Store.Read($loc.Path)) { throw "Destination already exists: $($loc.RegistryPath)" }
            $changes = @(Get-WcmFieldChanges $loc $type $Options @{})
            if (!$Caller.ShouldProcess($loc.RegistryPath, "Create menu $type")) { return }
            $loc.Store.Create($loc.Path, $true)
            if ($type -eq 'Group') {
                $loc.Store.Create("$($loc.Path)\shell", $true)
                $loc.Store.Set($loc.Path, 'SubCommands', '', 'String')
            } else { $loc.Store.Create("$($loc.Path)\command", $true) }
            Write-WcmFields $loc.Store $changes
            $resultLocation = $loc
        } else {
            $loc = Resolve-WcmSource $Options $tx
            $shape = Get-WcmRequiredShape $loc
            if ($Options.ContainsKey('InputObject') -and $shape.Type -ne $Options['InputObject'].Type) {
                throw "The item type at '$($loc.RegistryPath)' has changed. Read the item again."
            }
            if ($Action -eq 'Set') {
                $changes = @(Get-WcmFieldChanges $loc $shape.Type $Options $shape.Metadata $shape)
                if (!$Caller.ShouldProcess($loc.RegistryPath, 'Update menu properties')) { return }
                Write-WcmFields $loc.Store $changes
                $resultLocation = $loc
            } else {
                if ($Action -eq 'Remove' -and $shape.Type -eq 'Group' -and $shape.Body.Children.Length -and !$Options['Recurse']) {
                    throw 'Removing a populated group requires -Recurse.'
                }
                $tree = Get-WcmTree $loc $shape $tx
                if ($Action -eq 'Remove') {
                    if (!$Caller.ShouldProcess($loc.RegistryPath, 'Remove menu item')) { return }
                    Assert-WcmTreeSnapshot $tree $loc
                    Remove-WcmTree $tree
                } else {
                    $target = $Options['DestinationTarget']
                    if (!$target) { $target = $loc.Target }
                    $scope = $Options['DestinationScope']
                    if (!$scope) { $scope = $loc.Scope }
                    $dest = New-WcmLocation $target $scope $Options['DestinationKeyPath'] $tx
                    if ($dest.RegistryPath.StartsWith($loc.RegistryPath + '\', [StringComparison]::OrdinalIgnoreCase)) {
                        throw 'Destination is inside the source.'
                    }
                    if ($dest.Store.Read($dest.Path)) { throw "Destination already exists: $($dest.RegistryPath)" }
                    if ($dest.KeyPath.Contains('\') -and ($shape.Node.Values.ContainsKey('Extended') -or $shape.Node.Values.ContainsKey('Position'))) {
                        throw 'Clear root-only properties before transferring this item into a group.'
                    }
                    Assert-WcmParent $dest $tx
                    if (!$Caller.ShouldProcess("$($loc.RegistryPath) -> $($dest.RegistryPath)", "$Action menu item")) { return }
                    Copy-WcmTree $tree $dest $tx
                    Assert-WcmTreeSnapshot $tree $dest
                    if ($Action -eq 'Move') {
                        Assert-WcmTreeSnapshot $tree $loc
                        Remove-WcmTree $tree
                    }
                    $resultLocation = $dest
                }
            }
        }
        if ($resultLocation) {
            $shape = Get-WcmRequiredShape $resultLocation
            $result = ConvertTo-WcmItem $resultLocation $shape
        }
        $tx.Commit()
        if ($resultLocation) { $result }
    } finally { $tx.Dispose() }
}
