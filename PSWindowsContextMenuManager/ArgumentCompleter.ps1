function Get-WcmPathCompletion {
    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
    $prefix = $wordToComplete -replace "^'|'$","" -replace "''","'"
    $prefix = $prefix.Trim('"').Replace('/', '\')
    $parent = [Wcm.Windows.MenuKeyPath]::GetParent($prefix)
    $leaf = [Wcm.Windows.MenuKeyPath]::GetLeaf($prefix)
    $target = $fakeBoundParameters['Target']
    $scope = $fakeBoundParameters['Scope']
    if ($fakeBoundParameters['InputObject']) {
        $target = $fakeBoundParameters['InputObject'].Target
        if (!$scope) { $scope = $fakeBoundParameters['InputObject'].Scope }
    }
    if ($parameterName -eq 'DestinationKeyPath') {
        if ($fakeBoundParameters['DestinationTarget']) { $target = $fakeBoundParameters['DestinationTarget'] }
        if ($fakeBoundParameters['DestinationScope']) { $scope = $fakeBoundParameters['DestinationScope'] }
    }
    if (!$scope) {
        if ($parameterName -eq 'ParentLiteralKeyPath') {
            $scope = @('CurrentUser')
        } elseif ($commandName -match '^(Set|Copy|Move|Remove)-' -and $fakeBoundParameters['InputObject'] -and $fakeBoundParameters['InputObject'].Scope -ne 'Effective') {
            $scope = @($fakeBoundParameters['InputObject'].Scope)
        } else {
            $scope = @('CurrentUser','LocalMachine')
        }
    } elseif ($scope -eq 'Effective') {
        $scope = @('CurrentUser','LocalMachine')
    } else {
        $scope = @($scope)
    }
    $targets = @($target)
    if (!$target) { $targets = [Enum]::GetNames([Wcm.Windows.MenuTarget]) }
    $matchesByPath = @{}
    $reader = New-WcmReader
    foreach ($physicalScope in $scope) {
      foreach ($context in $targets) {
        try {
            $parentPath = $null
            if ($parent) {
                $parentItem = $reader.TryGetItem($context, $parent, $physicalScope)
                if (!$parentItem -or $parentItem.Type -ne 'Group') { continue }
                $parentPath = $parentItem.KeyPath
            }
            foreach ($child in $reader.GetChildItems($context, $parentPath, $physicalScope, 1)) {
                if ($parameterName -ne 'LiteralKeyPath' -and $child.Type -ne 'Group') { continue }
                $key = $child.KeyPath.Split('\')[-1]
                if (!$key.StartsWith($leaf, [StringComparison]::OrdinalIgnoreCase)) { continue }
                $value = $child.KeyPath
                if ($parameterName -eq 'DestinationKeyPath') { $value += '\' }
                $description = "$physicalScope - $($child.Type) - $($child.Name)"
                $matchesByPath[$value] = @($matchesByPath[$value] | Where-Object { $_ -ne $description }) + $description
            }
        } catch { continue }
      }
    }
    foreach ($value in ($matchesByPath.Keys | Sort-Object)) {
        $quoted = "'" + $value.Replace("'","''") + "'"
        [System.Management.Automation.CompletionResult]::new(
            $quoted, $value, 'ParameterValue', ($matchesByPath[$value] -join ', '))
    }
}
