function Get-WcmPathCompletion {
    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
    $prefix = $wordToComplete -replace "^'|'$","" -replace "''","'"
    $prefix = $prefix.Trim('"').Replace('/', '\')
    $parent = Get-WcmParentPath $prefix
    $leaf = $prefix.Substring($prefix.LastIndexOf('\') + 1)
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
    if (!$target) { $targets = $script:classes.Keys }
    $matchesByPath = @{}
    foreach ($physicalScope in $scope) {
      foreach ($context in $targets) {
        try {
            $loc = New-WcmLocation $context $physicalScope $parent
            if ($parent) {
                $shape = Find-WcmShape $loc
                if (!$shape -or $shape.Type -ne 'Group') { continue }
                $body = $shape.Body
            } else { $body = $loc.Store.Read("$($loc.Path)\shell") }
            if (!$body) { continue }
            foreach ($child in Get-WcmChildShapes $loc $body) {
                if ($parameterName -ne 'LiteralKeyPath' -and $child.Shape.Type -ne 'Group') { continue }
                $key = $child.KeyPath.Split('\')[-1]
                if (!$key.StartsWith($leaf, [StringComparison]::OrdinalIgnoreCase)) { continue }
                $value = $child.KeyPath
                if ($parameterName -eq 'DestinationKeyPath') { $value += '\' }
                $label = $child.Shape.Node.Values[$child.Shape.Label].Data
                $description = "$physicalScope - $($child.Shape.Type) - $label"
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
