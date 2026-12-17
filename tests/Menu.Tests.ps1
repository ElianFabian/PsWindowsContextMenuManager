param([string] $ModuleManifest)

# Tests for the PowerShell layer only: exports, packaging, parameter binding, pipeline input,
# ShouldProcess, snapshot handling, completion and output objects. Menu rules belong to the
# .NET API and are tested in ContextMenuReader.Tests.ps1 and ContextMenuEditor.Tests.ps1.
# All mutable views are redirected before each test, including the effective view.
Describe 'Wcm public API' {
    BeforeAll {
        $manifestPath = $ModuleManifest
        if (!$manifestPath) {
            $manifestPath = Join-Path (Split-Path $PSScriptRoot) 'PSWindowsContextMenuManager/PSWindowsContextMenuManager.psd1'
        }
        $module = Import-Module $manifestPath -Force -PassThru -ErrorAction Stop
        $expectedExports = 'ConvertTo-WcmRegistryPath','Copy-WcmItem','Get-WcmChildItem','Get-WcmItem','Invoke-WcmItem',
            'Get-WcmItemRegistryValue','Move-WcmItem','New-WcmCondition','New-WcmItem','Remove-WcmItem',
            'Remove-WcmItemRegistryValue','Set-WcmItemRegistryValue','Set-WcmItemProperty','Split-WcmKeyPath',
            'Test-WcmCommandItem','Test-WcmGroupItem','Test-WcmKeyPath'
        function Assert-Equal($Actual, $Expected) {
            if (![object]::Equals($Actual, $Expected)) { throw "Expected [$Expected], got [$Actual]." }
        }
        function Assert-Fails([scriptblock] $Run, [string] $Pattern) {
            # Pester 5 isolates test scopes, so a preference assigned in BeforeEach
            # is not guaranteed to reach this helper's scope, especially on PS 7.
            # Make non-terminating WriteError output terminating for the assertion.
            $ErrorActionPreference = 'Stop'
            try { & $Run } catch {
                if ($_.Exception.Message -notmatch $Pattern) { throw "Unexpected error: $_" }
                return
            }
            throw "Expected an error matching '$Pattern'."
        }
        function Set-FixtureValue($Key, $Name, $Value, $Kind = 'String') {
            $handle = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey("$fixture\$Key")
            try { $handle.SetValue($Name, $Value, $Kind) } finally { $handle.Dispose() }
        }
        function Get-FixtureSnapshot($Relative = '') {
            $path = $fixture
            if ($Relative) { $path += "\$Relative" }
            $handle = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($path)
            if (!$handle) { return }
            try {
                "K|$Relative"
                foreach ($name in ($handle.GetValueNames() | Sort-Object)) {
                    $raw = $handle.GetValue($name, $null, 'DoNotExpandEnvironmentNames')
                    "V|$name|$($handle.GetValueKind($name))|$raw"
                }
                foreach ($child in ($handle.GetSubKeyNames() | Sort-Object)) {
                    $next = $child
                    if ($Relative) { $next = "$Relative\$child" }
                    Get-FixtureSnapshot $next
                }
            } finally { $handle.Dispose() }
        }
    }

    BeforeEach {
        $ErrorActionPreference = 'Stop'
        $fixture = 'Software\Wcm.Tests.' + [guid]::NewGuid().ToString('N')
        $root = [Microsoft.Win32.Registry]::CurrentUser
        $h = $root.CreateSubKey($fixture)
        try { $h.SetValue('FixtureOwner', $fixture) } finally { $h.Dispose() }
        foreach ($scope in 'CurrentUser','LocalMachine','Effective') {
            $root.CreateSubKey("$fixture\$scope").Dispose()
        }
        Set-FixtureValue 'sentinel' 'keep' 'unchanged'
        & $module {
            param($base)
            $script:productionStores = $script:stores
            $script:stores = @{}
            foreach ($scope in 'CurrentUser','LocalMachine','Effective') {
                $script:stores[$scope] = @{ Hive = 'CurrentUser'; Name = 'HKEY_CURRENT_USER'; Anchor = "$base\$scope" }
            }
        } $fixture
    }
    AfterEach {
        & $module { $script:stores = $script:productionStores }
        if ($fixture -cnotmatch '^Software\\Wcm\.Tests\.[0-9a-f]{32}$') { throw 'Refusing fixture cleanup outside the test prefix.' }
        $h = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($fixture)
        try { Assert-Equal $h.GetValue('FixtureOwner') $fixture } finally { $h.Dispose() }
        $sentinel = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("$fixture\sentinel")
        try { Assert-Equal $sentinel.GetValue('keep') 'unchanged' } finally { $sentinel.Dispose() }
        [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($fixture)
    }

    It 'exports exactly the public contract and supports each literal target' {
        Assert-Equal (($module.ExportedFunctions.Keys | Sort-Object) -join ',') (($expectedExports | Sort-Object) -join ',')
        foreach ($entry in @{ File='*'; Directory='Directory'; Desktop='Directory\Background'; Drive='Drive' }.GetEnumerator()) {
            Assert-Equal (ConvertTo-WcmRegistryPath -Target $entry.Key) "Registry::HKEY_CURRENT_USER\$fixture\Effective\$($entry.Value)"
            $item = New-WcmItem -Target $entry.Key -Key Demo -Name Demo -Command 'demo "%1"'
            Assert-Equal $item.Target $entry.Key
            Assert-Equal $item.Scope 'CurrentUser'
            Assert-Equal $item.PSObject.TypeNames[0] 'Wcm.MenuItem'
            Assert-Equal $item.Type 'Command'
            Assert-Equal $item.ParentKeyPath ''
            Assert-Equal ($item.PSObject.Properties.Name -contains 'Metadata') $false
            Assert-Equal (ConvertTo-WcmRegistryPath -Target $entry.Key -Scope CurrentUser -LiteralKeyPath Demo) $item.RegistryPath
        }
        foreach ($command in 'New-WcmItem', 'Set-WcmItemProperty') {
            Assert-Equal ((Get-Command $command).Parameters.Keys -match 'Metadata').Count 0
        }
    }

    It 'loads the packaged Windows backend assembly when one is present' {
        $framework = if ($PSVersionTable.PSEdition -eq 'Desktop') { 'net452' } else { 'netstandard2.0' }
        $expectedAssembly = Join-Path $module.ModuleBase "lib/$framework/Wcm.Windows.dll"
        if (Test-Path -LiteralPath $expectedAssembly -PathType Leaf) {
            $actualAssembly = [IO.Path]::GetFullPath([Wcm.Windows.RegistryStore].Assembly.Location)
            Assert-Equal $actualAssembly ([IO.Path]::GetFullPath($expectedAssembly))
        }
        Assert-Equal ([Wcm.Windows.RegistryStore].FullName) 'Wcm.Windows.RegistryStore'
    }

    It 'binds batch paths, pipeline input and depth, and reports each failing path separately' {
        $null = New-WcmItem -Target File -Type Group -Key Tools -Name Tools
        $leaf = New-WcmItem -Target File -ParentLiteralKeyPath Tools -Key 'A [1]' -Name Leaf -Command 'tool "%1"'
        $null = New-WcmItem -Target File -Type Group -ParentLiteralKeyPath Tools -Key More -Name More
        $null = New-WcmItem -Target File -ParentLiteralKeyPath Tools/More -Key Deep -Name Deep -Command probe
        $read = @{Target='File'; Scope='CurrentUser'}
        Assert-Equal (@(Get-WcmChildItem @read).Count) 1
        Assert-Equal (@(Get-WcmChildItem @read -LiteralKeyPath Tools).Count) 2
        Assert-Equal (@(Get-WcmChildItem @read -LiteralKeyPath Tools -Depth 1).Count) 3
        Assert-Equal (@(Get-WcmChildItem @read -LiteralKeyPath Tools -Recurse).Count) 3
        Assert-Equal (@(Get-WcmChildItem @read -LiteralKeyPath Tools -Depth 0 -Recurse).Count) 2
        Assert-Equal ((Get-WcmChildItem @read -LiteralKeyPath 'Tools/A [1]').KeyPath) $leaf.KeyPath
        Assert-Equal (('Tools','missing' | Test-WcmKeyPath @read) -join ',') 'True,False'
        Assert-Equal ((Test-WcmGroupItem @read -LiteralKeyPath 'Tools','Tools/A [1]') -join ',') 'True,False'
        Assert-Equal ((Test-WcmCommandItem @read -LiteralKeyPath 'Tools','Tools/A [1]') -join ',') 'False,True'
        Assert-Equal (('Tools/More/Deep','Tools' | Split-WcmKeyPath) -join '|') 'Tools\More|'
        Assert-Equal (Split-WcmKeyPath -LiteralKeyPath 'Tools/More/Deep' -Leaf) 'Deep'
        $output = @(Get-WcmItem @read -LiteralKeyPath Tools, missing, Tools/More -ErrorAction Continue 2>&1)
        Assert-Equal (@($output | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] }).KeyPath -join ',') 'Tools,Tools\More'
        $failures = @($output | Where-Object { $_ -is [Management.Automation.ErrorRecord] })
        Assert-Equal $failures.Count 1
        Assert-Equal ($failures[0].Exception.Message -match 'missing') $true
        Assert-Fails { Split-WcmKeyPath -LiteralKeyPath '..' } 'Invalid literal menu path'
    }

    It 'maps item parameters to changes and clears optional properties with empty values' {
        $png = New-WcmCondition -Property FileExtension -Equal '.png'
        $item = New-WcmItem -Target Directory -Key EditItem -Name Edit -Command 'a "%1"' -Extended -Position Top -IconPath 'shell32.dll,5' `
            -SelectionMode Batch -ShowUacShield -AppliesTo $png
        Assert-Equal $item.IsExtended $true
        Assert-Equal $item.Position 'Top'
        Assert-Equal $item.IconPath 'shell32.dll,5'
        Assert-Equal $item.SelectionMode 'Batch'
        Assert-Equal $item.ShowUacShield $true
        Assert-Equal $item.AppliesTo 'System.FileExtension:=".png"'
        $changed = $item | Set-WcmItemProperty -Name 'New label'
        Assert-Equal $changed.Name 'New label'
        Assert-Equal $changed.Command 'a "%1"'
        Assert-Equal $changed.SelectionMode 'Batch'
        $changed = $changed | Set-WcmItemProperty -Extended:$false -Position '' -IconPath '' -SelectionMode '' -ShowUacShield:$false -AppliesTo $null
        Assert-Equal $changed.IsExtended $false
        Assert-Equal $changed.Position $null
        Assert-Equal $changed.IconPath $null
        Assert-Equal $changed.SelectionMode $null
        Assert-Equal $changed.ShowUacShield $false
        Assert-Equal $changed.AppliesTo $null
        $handle = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("$fixture\CurrentUser\Directory\shell\EditItem")
        try { Assert-Equal (($handle.GetValueNames() | Sort-Object) -join ',') '' }
        finally { $handle.Dispose() }
        $group = New-WcmItem -Target File -Type Group -Key Group -Name Group
        Assert-Equal $group.Type 'Group'
        Assert-Equal $group.ChildCount 0
        Assert-Fails { $changed | Set-WcmItemProperty -SelectionMode Unsupported } 'ValidateSet'
        Assert-Fails { New-WcmItem -Target File -Key Raw -Name X -Command x -AppliesTo 'System.FileExtension=".png"' } 'New-WcmCondition'
        Assert-Fails { $group | Set-WcmItemProperty -Command x } 'command items'
    }

    It 'builds conditions from every New-WcmCondition parameter set' {
        $all = New-WcmCondition -AllOf {
            New-WcmCondition -Property FileExtension -Equal '.png'
            New-WcmCondition -Property Size -GreaterThan 1MB
        }
        Assert-Equal $all.PSTypeNames[0] 'Wcm.MenuCondition'
        Assert-Equal $all.Kind 'Group'
        Assert-Equal $all.ToAqs() '(System.FileExtension:=".png" AND System.Size:>1048576)'
        $any = New-WcmCondition -AnyOf { New-WcmCondition -Property FileName -StartsWith 'sample' }
        Assert-Equal $any.ToAqs() '(System.FileName:~<"sample")'
        $tokens = @{ Equal = '='; NotEqual = '<>'; GreaterThan = '>'; GreaterThanOrEqual = '>='; LessThan = '<'
            LessThanOrEqual = '<='; StartsWith = '~<'; EndsWith = '~>'; Contains = '~=' }
        foreach ($entry in $tokens.GetEnumerator()) {
            $arguments = @{ Property = 'FileName'; $entry.Key = 'x' }
            Assert-Equal (New-WcmCondition @arguments).ToAqs() "System.FileName:$($entry.Value)`"x`""
            Assert-Equal (New-WcmCondition -Property FileName -Operator $entry.Key -Value 'x').ToAqs() "System.FileName:$($entry.Value)`"x`""
        }
        $date = [datetime]::SpecifyKind([datetime]'2026-01-02T03:04:05', [DateTimeKind]::Utc)
        Assert-Equal (New-WcmCondition -Property DateModified -GreaterThan $date).ToAqs() 'System.DateModified:>2026-01-02T03:04:05Z'
        $item = New-WcmItem -Target File -Key Conditional -Name Conditional -Command x -AppliesTo $all
        Assert-Equal $item.AppliesTo $all.ToAqs()
        Assert-Fails { New-WcmCondition -Property FileExtension -Equal "a$([char]0)b" } 'null characters'
        Assert-Fails { New-WcmCondition -Property Size -Contains 10 } 'numeric comparison'
        Assert-Fails { New-WcmCondition -AllOf { 'not a condition' } } 'must emit'
        Assert-Fails { New-WcmCondition -AllOf { } } 'must emit'
    }

    It 'previews every write without changing the registry and still validates the request' {
        $empty = (Get-FixtureSnapshot) -join "\n"
        New-WcmItem -Target Drive -Key Tools -Name Tools -Type Group -WhatIf
        Assert-Equal ((Get-FixtureSnapshot) -join "\n") $empty
        $item = New-WcmItem -Target File -Key A -Name A -Command a
        $null = $item | Set-WcmItemRegistryValue -Name Existing -Kind DWord -Value 1
        $saved = (Get-FixtureSnapshot) -join "\n"
        $item | Set-WcmItemProperty -Name B -IconPath 'x.ico' -WhatIf
        $item | Copy-WcmItem -DestinationKeyPath B -WhatIf
        $item | Move-WcmItem -DestinationKeyPath B -WhatIf
        $item | Remove-WcmItem -WhatIf
        $item | Set-WcmItemRegistryValue -Name Preview -Kind DWord -Value 7 -WhatIf
        Remove-WcmItemRegistryValue -Target File -Scope CurrentUser -LiteralKeyPath A -Name Existing -WhatIf
        Assert-Equal ((Get-FixtureSnapshot) -join "\n") $saved
        Assert-Fails { $item | Set-WcmItemProperty -Extended -IconPath x.ico -WhatIf -Command ' ' } 'must contain text'
        Assert-Fails { New-WcmItem -Target File -Type Group -Key Another -Name Group -Command bad -WhatIf } 'command items'
        Assert-Equal ((Get-FixtureSnapshot) -join "\n") $saved
    }

    It 'passes registry value parameters to the API and returns Wcm.ItemRegistryValue objects' {
        $item = New-WcmItem -Target File -Key Values -Name Values -Command 'tool.exe "%1"'
        $values = @(
            @{ Name = 'ExtraString'; Kind = 'String'; Value = 'literal' }
            @{ Name = 'ExtraExpandString'; Kind = 'ExpandString'; Value = '%SystemRoot%\System32' }
            @{ Name = 'ExtraDWord'; Kind = 'DWord'; Value = 4294967295 }
            @{ Name = 'ExtraQWord'; Kind = 'QWord'; Value = [uint64] 18446744073709551615 }
            @{ Name = 'ExtraMultiString'; Kind = 'MultiString'; Value = [string[]] @('one','two') }
            @{ Name = 'ExtraBinary'; Kind = 'Binary'; Value = [byte[]] @(0,127,255) }
        )
        foreach ($entry in $values) {
            $written = $item | Set-WcmItemRegistryValue -Name $entry.Name -Kind $entry.Kind.ToLowerInvariant() -Value $entry.Value
            Assert-Equal $written.PSObject.TypeNames[0] 'Wcm.ItemRegistryValue'
            Assert-Equal $written.Kind $entry.Kind
            Assert-Equal $written.Target File
            Assert-Equal $written.Type Command
            Assert-Equal $written.Scope CurrentUser
            Assert-Equal $written.KeyPath Values
        }
        Assert-Equal ((@($item | Get-WcmItemRegistryValue).Name | Sort-Object) -join ',') (($values.Name | Sort-Object) -join ',')
        $byPath = @{ Target = 'File'; Scope = 'CurrentUser'; LiteralKeyPath = 'Values' }
        Assert-Equal (Get-WcmItemRegistryValue @byPath -Name ExtraDWord).Value ([uint32] 4294967295)
        Assert-Equal ((Get-WcmItemRegistryValue @byPath -Name ExtraBinary).Value -join ',') '0,127,255'
        Assert-Equal ((Get-WcmItemRegistryValue @byPath -Name ExtraMultiString).Value -join ',') 'one,two'
        $item | Remove-WcmItemRegistryValue -Name ExtraString
        Remove-WcmItemRegistryValue @byPath -Name ExtraBinary
        Assert-Equal @($item | Get-WcmItemRegistryValue).Count 4
        Assert-Fails { $item | Get-WcmItemRegistryValue -Name ExtraString } 'does not exist'
        Assert-Fails { $item | Set-WcmItemRegistryValue -Name Icon -Kind String -Value x } 'managed by'
        Assert-Fails { $item | Set-WcmItemRegistryValue -Name InvalidKind -Kind None -Value x } 'ValidateSet'
        Assert-Fails { $item | Set-WcmItemRegistryValue -Name '' -Kind String -Value x } 'null or empty'
        Assert-Fails { $item | Set-WcmItemRegistryValue -Name Bad -Kind MultiString -Value one } 'string array'
    }

    It 'resolves a merged snapshot against physical keys and rejects stale or ambiguous inputs' {
        foreach ($scope in 'Effective','CurrentUser','LocalMachine') {
            Set-FixtureValue "$scope\Drive\shell\Same" '' $scope
            Set-FixtureValue "$scope\Drive\shell\Same\command" '' example
        }
        $merged = Get-WcmItem -Target Drive -LiteralKeyPath Same
        Assert-Equal $merged.Scope Effective
        Assert-Fails { $merged | Set-WcmItemProperty -Name Wrong } 'physical'
        $item = $merged | Set-WcmItemProperty -Scope CurrentUser -Name UserOnly
        Assert-Equal $item.Scope CurrentUser
        Assert-Equal (Get-WcmItem -Target Drive -Scope LocalMachine -LiteralKeyPath Same).Name LocalMachine
        Set-FixtureValue 'CurrentUser\Drive\shell\Same\command' DelegateExecute other
        Assert-Fails { $item | Remove-WcmItem } 'supported'
    }

    It 'uses the validated logical identity even when a caller changes a snapshot registry path' {
        $item = New-WcmItem -Target File -Key Mine -Name Mine -Command original
        $sibling = New-WcmItem -Target File -Key Keep -Name Keep -Command keep
        $item.RegistryPath = $sibling.RegistryPath
        $changed = $item | Set-WcmItemProperty -Name Updated
        Assert-Equal $changed.Key Mine
        Assert-Equal (Get-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath Keep).Name Keep
        $item | Remove-WcmItem
        $null = New-WcmItem -Target File -Key Mine -Name Replacement -Type Group
        Assert-Fails { $item | Remove-WcmItem -Recurse } 'type.*changed'
        Assert-Equal (Test-WcmGroupItem -Target File -Scope CurrentUser -LiteralKeyPath Mine) $true
    }

    It 'defaults mutations by path to CurrentUser and never changes a machine item from the effective view' {
        $null = New-WcmItem -Target Drive -Scope LocalMachine -Key Machine -Name Machine -Command example
        Set-FixtureValue 'Effective\Drive\shell\Machine' '' Machine
        Set-FixtureValue 'Effective\Drive\shell\Machine\command' '' example
        $view = Get-WcmItem -Target Drive -LiteralKeyPath Machine
        Assert-Equal $view.Scope Effective
        $before = (Get-FixtureSnapshot) -join '|'
        Assert-Fails { $view | Remove-WcmItem } 'physical'
        Assert-Fails { Remove-WcmItem -Target Drive -LiteralKeyPath Machine } 'supported menu item'
        Assert-Equal ((Get-FixtureSnapshot) -join '|') $before
        $view | Remove-WcmItem -Scope LocalMachine
        Assert-Equal (Test-WcmKeyPath -Scope LocalMachine -Target Drive -LiteralKeyPath Machine) $false
    }

    It 'completes quoted logical paths and limits parent suggestions to groups' {
        $null = New-WcmItem -Target File -Key Tools -Name Tools -Type Group
        $null = New-WcmItem -Target File -ParentLiteralKeyPath Tools -Key "Open Bob's [file]" -Name Open -Command open
        $null = New-WcmItem -Target File -Scope LocalMachine -Key 'Other scope' -Name 'Machine item' -Command machine
        $null = New-WcmItem -Target File -Scope LocalMachine -Type Group -Key Tools -Name 'Machine tools'
        $null = New-WcmItem -Target File -Scope LocalMachine -ParentLiteralKeyPath Tools -Key 'Open Bob''s [file]' -Name 'Machine open' -Command machine
        $line = "Get-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath Tools\Op"
        $currentUserResults = (TabExpansion2 $line $line.Length).CompletionMatches
        Assert-Equal (@($currentUserResults | Where-Object CompletionText -eq "'Tools\Open Bob''s [file]'").Count) 1
        Assert-Equal ($currentUserResults[0].ToolTip.Contains('CurrentUser')) $true
        $line = "Get-WcmItem -Target File -Scope LocalMachine -LiteralKeyPath Tools\Op"
        $machineResults = (TabExpansion2 $line $line.Length).CompletionMatches
        Assert-Equal (@($machineResults | Where-Object CompletionText -eq "'Tools\Open Bob''s [file]'").Count) 1
        Assert-Equal ($machineResults[0].ToolTip.Contains('LocalMachine')) $true
        $line = "Get-WcmItem -Target File -Scope Effective -LiteralKeyPath Tools\Op"
        $effectiveResults = (TabExpansion2 $line $line.Length).CompletionMatches
        Assert-Equal (@($effectiveResults | Where-Object CompletionText -eq "'Tools\Open Bob''s [file]'").Count) 1
        Assert-Equal ($effectiveResults[0].ToolTip.Contains('CurrentUser')) $true
        Assert-Equal ($effectiveResults[0].ToolTip.Contains('LocalMachine')) $true
        $line = "Remove-WcmItem -Target File -LiteralKeyPath 'Other"
        $removeResults = (TabExpansion2 $line $line.Length).CompletionMatches
        Assert-Equal ($removeResults[0].CompletionText) "'Other scope'"
        Assert-Equal ($removeResults[0].ToolTip.Contains('LocalMachine')) $true
        $line = "Remove-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath 'Other"
        Assert-Equal ((TabExpansion2 $line $line.Length).CompletionMatches.Count) 0
        $line = 'New-WcmItem -Target File -ParentLiteralKeyPath To'
        $parentResults = (TabExpansion2 $line $line.Length).CompletionMatches
        Assert-Equal ($parentResults.CompletionText -contains "'Tools'") $true
        Assert-Equal ($parentResults[0].ToolTip.Contains('CurrentUser')) $true
        $null = New-WcmItem -Target Drive -Scope LocalMachine -Type Group -Key DestGroup -Name Destination
        $line = 'Copy-WcmItem -Target File -LiteralKeyPath Tools -DestinationTarget Drive -DestinationScope LocalMachine -DestinationKeyPath Dest'
        Assert-Equal ((TabExpansion2 $line $line.Length).CompletionMatches.CompletionText -contains "'DestGroup\'") $true
        Push-Location $PSScriptRoot
        try {
            # Menu.Tests.ps1 exists here. It must never complete a logical menu path.
            $line = 'Get-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath Menu.Te'
            Assert-Equal ((TabExpansion2 $line $line.Length).CompletionMatches.Count) 0
        } finally { Pop-Location }
    }

    It 'opens only validated item paths and keeps navigation separate from command execution' {
        $item = New-WcmItem -Target File -Key 'A [1]' -Name 'Example' -Command 'never-run'
        Mock -ModuleName PSWindowsContextMenuManager Open-WcmRegistryEditor { param($Path) $Path }
        $received = Invoke-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath 'A [1]'
        Assert-Equal $received $item.RegistryPath
        Assert-Fails { Invoke-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath Missing } 'supported menu item'
        Assert-MockCalled -ModuleName PSWindowsContextMenuManager Open-WcmRegistryEditor -Times 1 -Exactly -Scope It
    }
}
