param([string] $ModuleManifest)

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
            Assert-Equal $item.Metadata.Count 0
            Assert-Equal (ConvertTo-WcmRegistryPath -Target $entry.Key -Scope CurrentUser -LiteralKeyPath Demo) $item.RegistryPath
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

    It 'walks supported groups with batch, pipeline, depth and literal paths' {
        $group = New-WcmItem -Target File -Type Group -Key Tools -Name 'My tools' -Extended -Position Top
        $leaf = New-WcmItem -Target File -ParentLiteralKeyPath Tools -Key 'A [1]' -Name Leaf -Command 'tool "%1"'
        $null = New-WcmItem -Target File -Type Group -ParentLiteralKeyPath Tools -Key More -Name More
        $null = New-WcmItem -Target File -ParentLiteralKeyPath Tools/More -Key Deep -Name Deep -Command probe
        $read = @{Target='File'; Scope='CurrentUser'}
        Assert-Equal (Get-WcmItem @read -LiteralKeyPath Tools).ChildCount 2
        Assert-Equal ($leaf.IsExtended) $false
        Assert-Equal ($group.IsExtended) $true
        Assert-Equal (@(Get-WcmChildItem @read -LiteralKeyPath Tools -Depth 0 -Recurse).Count) 2
        Assert-Equal (@(Get-WcmChildItem @read -LiteralKeyPath Tools -Depth 1).Count) 3
        Assert-Equal ((Get-WcmChildItem @read -LiteralKeyPath 'Tools/A [1]').KeyPath) $leaf.KeyPath
        Assert-Equal (('Tools','missing' | Test-WcmKeyPath @read) -join ',') 'True,False'
        Assert-Equal ((Test-WcmGroupItem @read -LiteralKeyPath 'Tools','Tools/A [1]') -join ',') 'True,False'
        Assert-Equal ((Test-WcmCommandItem @read -LiteralKeyPath 'Tools','Tools/A [1]') -join ',') 'False,True'
        Assert-Equal (Split-WcmKeyPath -LiteralKeyPath 'Tools/More/Deep') 'Tools\More'
        Assert-Equal (Split-WcmKeyPath -LiteralKeyPath 'Tools/More/Deep' -Leaf) 'Deep'
        Assert-Equal (Split-WcmKeyPath -LiteralKeyPath 'Tools') ''
    }

    It 'updates only supplied fields and round-trips string metadata' {
        $item = New-WcmItem -Target Directory -Key EditItem -Name Edit -Command 'a "%1"' -Extended -Position Top -IconPath 'shell32.dll,5' -Metadata @{Project='tools'; Date='2026-01-02T03:04:05Z'}
        $changed = $item | Set-WcmItemProperty -Name 'New label' -Metadata @{'any key'='  '; Count='literal'; Project='editor'}
        Assert-Equal $changed.Key 'EditItem'
        Assert-Equal $changed.Name 'New label'
        Assert-Equal $changed.Command 'a "%1"'
        Assert-Equal $changed.Metadata['any key'] '  '
        Assert-Equal $changed.Metadata['Date'] '2026-01-02T03:04:05Z'
        Assert-Equal $changed.Metadata['Project'] 'editor'
        $changed = $changed | Set-WcmItemProperty -Extended:$false -Position '' -IconPath '' -Command '"C:\A B.exe" "%1"' -RemoveMetadataKey 'any key','Count','Project','Date'
        Assert-Equal $changed.IsExtended $false
        Assert-Equal $changed.IconPath $null
        Assert-Equal $changed.Position $null
        Assert-Equal $changed.Metadata.Count 0
        Assert-Equal $changed.Command '"C:\A B.exe" "%1"'
        $handle = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("$fixture\CurrentUser\Directory\shell\EditItem")
        try { Assert-Equal ($handle.GetValueNames() -contains 'PSWindowsContextMenuManager.Metadata') $false }
        finally { $handle.Dispose() }
    }

    It 'maps SelectionMode to the Shell MultiSelectModel and preserves it when copied' {
        foreach ($entry in @{ Single='Single'; Batch='Player'; PerItem='Document' }.GetEnumerator()) {
            $item = New-WcmItem -Target File -Key "Mode_$($entry.Key)" -Name $entry.Key -Command 'tool.exe "%1"' -SelectionMode $entry.Key
            Assert-Equal $item.SelectionMode $entry.Key
            $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("$fixture\CurrentUser\*\shell\Mode_$($entry.Key)")
            try { Assert-Equal $key.GetValue('MultiSelectModel') $entry.Value }
            finally { $key.Dispose() }
            $copy = Copy-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath $item.KeyPath -DestinationKeyPath "Copy_$($entry.Key)"
            Assert-Equal $copy.SelectionMode $entry.Key
        }
        $changed = Set-WcmItemProperty -Target File -Scope CurrentUser -LiteralKeyPath Mode_Batch -SelectionMode PerItem
        Assert-Equal $changed.SelectionMode 'PerItem'
        $changed = $changed | Set-WcmItemProperty -SelectionMode ''
        Assert-Equal $changed.SelectionMode $null
        Assert-Fails { Set-WcmItemProperty -Target File -Scope CurrentUser -LiteralKeyPath Mode_Single -SelectionMode Unsupported } 'ValidateSet'
        $group = New-WcmItem -Target File -Type Group -Key ModeGroup -Name Group
        Assert-Fails { $group | Set-WcmItemProperty -SelectionMode Batch } 'only to command'
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("$fixture\CurrentUser\*\shell\Mode_Single")
        try { Assert-Equal ($key.GetValueNames() -contains 'MultiSelectModel') $true }
        finally { $key.Dispose() }
    }

    It 'builds AppliesTo AQS conditions, updates and clears them, and keeps only supported shapes readable' {
        $condition = New-WcmCondition -AllOf {
            New-WcmCondition -Property FileExtension -Equal '.png'
            New-WcmCondition -Property Size -GreaterThan 1MB
        }
        $either = New-WcmCondition -AnyOf {
            New-WcmCondition -Property FileName -StartsWith 'sample'
            New-WcmCondition -Property FileName -EndsWith '.png'
        }
        Assert-Equal $either.PSTypeNames[0] 'Wcm.MenuCondition'
        Assert-Equal $either.Kind 'Group'
        $item = New-WcmItem -Target File -Key Conditional -Name Conditional -Command 'tool.exe "%1"' -AppliesTo $condition
        Assert-Equal $item.AppliesTo '(System.FileExtension:=".png" AND System.Size:>1048576)'
        $changed = $item | Set-WcmItemProperty -AppliesTo $either
        Assert-Equal $changed.AppliesTo '(System.FileName:~<"sample" OR System.FileName:~>".png")'
        $changed = $changed | Set-WcmItemProperty -AppliesTo (New-WcmCondition -Property FileName -Contains 'sample image')
        Assert-Equal $changed.AppliesTo 'System.FileName:~="sample image"'
        $changed = $changed | Set-WcmItemProperty -AppliesTo (New-WcmCondition -Property FileExtension -NotEqual '.tmp')
        Assert-Equal $changed.AppliesTo 'System.FileExtension:<>".tmp"'
        $changed = $changed | Set-WcmItemProperty -AppliesTo (New-WcmCondition -Property FileName -Equal 'a "quoted" name.png')
        Assert-Equal $changed.AppliesTo 'System.FileName:="a ""quoted"" name.png"'
        $date = [datetime]::SpecifyKind([datetime]'2026-01-02T03:04:05', [DateTimeKind]::Utc)
        $changed = $changed | Set-WcmItemProperty -AppliesTo (New-WcmCondition -Property DateModified -GreaterThan $date)
        Assert-Equal $changed.AppliesTo 'System.DateModified:>2026-01-02T03:04:05Z'
        $dateWithOffset = [DateTimeOffset]::new([datetime]'2026-01-02T03:04:05', [TimeSpan]::FromHours(2))
        $changed = $changed | Set-WcmItemProperty -AppliesTo (New-WcmCondition -Property DateCreated -LessThanOrEqual $dateWithOffset)
        Assert-Equal $changed.AppliesTo 'System.DateCreated:<=2026-01-02T03:04:05+02:00'
        $changed = $changed | Set-WcmItemProperty -AppliesTo $null
        Assert-Equal $changed.AppliesTo $null
        $raw = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("$fixture\CurrentUser\*\shell\Conditional")
        try { Assert-Equal ($raw.GetValueNames() -contains 'AppliesTo') $false } finally { $raw.Dispose() }

        Assert-Fails { New-WcmItem -Target File -Key BadCondition -Name X -Command x -AppliesTo 'System.FileExtension=".png"' } 'New-WcmCondition'
        $nullCharacter = "a$([char]0)b"
        $invalid = New-WcmCondition -Property FileExtension -Equal $nullCharacter
        Assert-Fails { Set-WcmItemProperty -Target File -LiteralKeyPath Conditional -AppliesTo $invalid } 'null characters'
        Assert-Fails { New-WcmCondition -AllOf { 'not a condition' } } 'must emit'
        Assert-Fails { New-WcmCondition -AllOf { } } 'must emit'
        Assert-Fails { Set-WcmItemProperty -Target File -LiteralKeyPath Conditional -AppliesTo (New-WcmCondition -Property Size -Contains 10) } 'integer value and a numeric comparison'
        Assert-Fails { Set-WcmItemProperty -Target File -LiteralKeyPath Conditional -AppliesTo (New-WcmCondition -Property FileExtension -Equal 10) } 'require a string value'
        Assert-Fails { Set-WcmItemProperty -Target File -LiteralKeyPath Conditional -AppliesTo (New-WcmCondition -Property DateCreated -Equal '2026-01-01') } 'require a DateTime'

        $group = New-WcmItem -Target File -Type Group -Key ConditionalGroup -Name Group -AppliesTo (New-WcmCondition -Property ItemName -StartsWith 'A')
        Assert-Equal $group.AppliesTo 'System.ItemName:~<"A"'
        Assert-Fails { $group | Set-WcmItemProperty -ShowUacShield } 'only to command'
        Set-FixtureValue 'CurrentUser\*\shell\ConditionalGroup' AppliesTo 'AQS' ExpandString
        Assert-Equal (Test-WcmKeyPath -Target File -Scope CurrentUser -LiteralKeyPath ConditionalGroup) $false
    }

    It 'writes the UAC shield marker without changing execution behavior and rejects reserved verbs' {
        $item = New-WcmItem -Target File -Key Shielded -Name Shielded -Command 'tool.exe "%1"' -ShowUacShield
        Assert-Equal $item.ShowUacShield $true
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("$fixture\CurrentUser\*\shell\Shielded")
        try {
            Assert-Equal $key.GetValueKind('HasLUAShield').ToString() 'String'
            Assert-Equal $key.GetValue('HasLUAShield') ''
        } finally { $key.Dispose() }
        $cleared = $item | Set-WcmItemProperty -ShowUacShield:$false
        Assert-Equal $cleared.ShowUacShield $false
        Assert-Fails { New-WcmItem -Target File -Key Open -Name X -Command x } 'reserved Shell verb'
        Assert-Fails { New-WcmItem -Target File -Key eDiT -Name X -Command x } 'reserved Shell verb'
        Assert-Fails { New-WcmItem -Target File -Key command -Name X -Command x } 'reserved Shell verb'
        $allowed = New-WcmItem -Target File -Key EditCustom -Name 'Edit custom' -Command x
        Assert-Equal $allowed.Type 'Command'
        Set-FixtureValue 'CurrentUser\*\shell\BadShield' '' 'Bad shield'
        Set-FixtureValue 'CurrentUser\*\shell\BadShield\command' '' 'example'
        Set-FixtureValue 'CurrentUser\*\shell\BadShield' HasLUAShield 'unexpected data'
        Assert-Equal (Test-WcmKeyPath -Target File -Scope CurrentUser -LiteralKeyPath BadShield) $false
    }

    It 'refuses duplicate keys, invalid paths, wrong parents and incompatible fields atomically' {
        $item = New-WcmItem -Target File -Key Leaf -Name Leaf -Command original
        $group = New-WcmItem -Target File -Key Group -Name Group -Type Group
        $saved = (Get-FixtureSnapshot) -join "\n"
        Assert-Fails { New-WcmItem -Target File -Key LEAF -Name Other -Command example } 'already exists'
        Assert-Fails { New-WcmItem -Target File -Key 'fake/leaf' -Name Demo -Command example } 'single key segment'
        Assert-Fails { New-WcmItem -Target File -Key 'missing' -Name Demo } 'command line'
        Assert-Fails { New-WcmItem -Target File -ParentLiteralKeyPath Leaf -Key Child -Name X -Command X } 'group'
        Assert-Fails { New-WcmItem -Target File -ParentLiteralKeyPath Group -Key Child -Name X -Command X -Extended } 'root'
        Assert-Fails { $group | Set-WcmItemProperty -Name Changed -Command bad } 'command items'
        Assert-Fails { $group | Set-WcmItemProperty -Command bad -WhatIf } 'command items'
        Assert-Fails { New-WcmItem -Target File -Type Group -Key Another -Name Group -Command bad -WhatIf } 'command items'
        Assert-Fails { $item | Set-WcmItemProperty -Name Changed -Metadata @{ invalid=123 } } 'string'
        Assert-Fails { $item | Set-WcmItemProperty -Scope LocalMachine -Name Changed } 'conflicts'
        foreach ($bad in '..','/x','a\\b','HKCU:/x',"x$([char]0)y") {
            if ($bad -eq 'HKCU:/x') {
                Assert-Fails { Remove-WcmItem -Target File -LiteralKeyPath $bad } 'supported|Invalid'
            } else { Assert-Fails { Split-WcmKeyPath -LiteralKeyPath $bad } 'Invalid' }
        }
        Assert-Equal ((Get-FixtureSnapshot) -join "\n") $saved
    }

    It 'previews every write without creating containers, changing values or removing keys' {
        $empty = (Get-FixtureSnapshot) -join "\n"
        New-WcmItem -Target Drive -Key Tools -Name Tools -Type Group -WhatIf
        Assert-Equal ((Get-FixtureSnapshot) -join "\n") $empty
        $item = New-WcmItem -Target File -Key A -Name A -Command a
        $saved = (Get-FixtureSnapshot) -join "\n"
        $item | Set-WcmItemProperty -Name B -Metadata @{x='y'} -WhatIf
        $item | Copy-WcmItem -DestinationKeyPath B -WhatIf
        $item | Move-WcmItem -DestinationKeyPath B -WhatIf
        $item | Remove-WcmItem -WhatIf
        Assert-Equal ((Get-FixtureSnapshot) -join "\n") $saved
    }

    It 'creates, reads, updates, copies, moves and removes all supported registry value kinds' {
        $item = New-WcmItem -Target File -Key RegistryValues -Name RegistryValues -Command 'tool.exe "%1"'
        $values = @(
            @{ Name = 'ExtraString'; Kind = 'String'; Value = 'literal' }
            @{ Name = 'ExtraExpandString'; Kind = 'ExpandString'; Value = '%SystemRoot%\System32' }
            @{ Name = 'ExtraDWord'; Kind = 'DWord'; Value = [uint32] 4294967295 }
            @{ Name = 'ExtraQWord'; Kind = 'QWord'; Value = [uint64] 18446744073709551615 }
            @{ Name = 'ExtraMultiString'; Kind = 'MultiString'; Value = [string[]] @('one','two') }
            @{ Name = 'ExtraBinary'; Kind = 'Binary'; Value = [byte[]] @(0,127,255) }
        )
        foreach ($entry in $values) {
            $written = $item | Set-WcmItemRegistryValue -Name $entry.Name -Kind $entry.Kind -Value $entry.Value
            Assert-Equal $written.Name $entry.Name
            Assert-Equal $written.Kind $entry.Kind
        }
        $updated = $item | Set-WcmItemRegistryValue -Name ExtraString -Kind string -Value updated
        Assert-Equal $updated.Value updated
        Assert-Equal $updated.Kind String

        $all = @($item | Get-WcmItemRegistryValue)
        Assert-Equal $all.Count 6
        Assert-Equal (($all.Name | Sort-Object) -join ',') (($values.Name | Sort-Object) -join ',')
        foreach ($entry in $values) {
            $read = Get-WcmItemRegistryValue -Target File -Scope CurrentUser -LiteralKeyPath RegistryValues -Name $entry.Name
            Assert-Equal $read.PSObject.TypeNames[0] 'Wcm.ItemRegistryValue'
            Assert-Equal $read.Target File
            Assert-Equal $read.Type Command
            Assert-Equal $read.Scope CurrentUser
            Assert-Equal $read.KeyPath RegistryValues
            Assert-Equal $read.Kind $entry.Kind
            switch ($entry.Kind) {
                'Binary' { Assert-Equal (($read.Value | ForEach-Object { [int] $_ }) -join ',') '0,127,255' }
                'MultiString' { Assert-Equal ($read.Value -join ',') 'one,two' }
                'DWord' { Assert-Equal ([uint64] $read.Value) ([uint64] 4294967295) }
                'QWord' { Assert-Equal ([decimal] $read.Value) ([decimal] 18446744073709551615) }
                default {
                    $expectedValue = if ($entry.Name -eq 'ExtraString') { 'updated' } else { $entry.Value }
                    Assert-Equal $read.Value $expectedValue
                }
            }
        }

        $renamed = $item | Set-WcmItemProperty -Name 'Still recognized'
        Assert-Equal $renamed.Name 'Still recognized'
        Assert-Equal (@($renamed | Get-WcmItemRegistryValue).Count) 6
        $copy = $renamed | Copy-WcmItem -DestinationKeyPath RegistryValuesCopy
        Assert-Equal (@($copy | Get-WcmItemRegistryValue).Count) 6
        $moved = $copy | Move-WcmItem -DestinationKeyPath RegistryValuesMoved
        Assert-Equal (@($moved | Get-WcmItemRegistryValue).Count) 6

        $handle = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("$fixture\CurrentUser\*\shell\RegistryValuesMoved")
        try {
            Assert-Equal $handle.GetValueKind('ExtraExpandString').ToString() ExpandString
            Assert-Equal $handle.GetValueKind('ExtraDWord').ToString() DWord
            Assert-Equal $handle.GetValueKind('ExtraQWord').ToString() QWord
            Assert-Equal $handle.GetValueKind('ExtraMultiString').ToString() MultiString
            Assert-Equal $handle.GetValueKind('ExtraBinary').ToString() Binary
        }
        finally { $handle.Dispose() }

        $moved | Remove-WcmItemRegistryValue -Name ExtraString
        Assert-Equal (@($moved | Get-WcmItemRegistryValue).Count) 5
        Assert-Fails { $moved | Get-WcmItemRegistryValue -Name ExtraString } 'does not exist'
        $moved | Remove-WcmItem -WhatIf
        Assert-Equal (Test-WcmCommandItem -Target File -Scope CurrentUser -LiteralKeyPath RegistryValuesMoved) $true

        $group = New-WcmItem -Target Directory -Type Group -Key RegistryValueGroup -Name RegistryValueGroup
        $group | Set-WcmItemRegistryValue -Name GroupFlag -Kind DWord -Value 1
        Assert-Equal (Get-WcmItemRegistryValue -Target Directory -Scope CurrentUser -LiteralKeyPath RegistryValueGroup -Name GroupFlag).Value ([uint32] 1)
        $groupCopy = $group | Copy-WcmItem -DestinationKeyPath RegistryValueGroupCopy
        Assert-Equal (@($groupCopy | Get-WcmItemRegistryValue).Count) 1
    }

    It 'protects built-in registry values and validates names, kinds and payloads' {
        $item = New-WcmItem -Target File -Key ReservedValues -Name ReservedValues -Command command
        foreach ($name in '', 'Icon', 'MUIVerb', 'SubCommands', 'AppliesTo', 'Extended', 'Position',
            'MultiSelectModel', 'HasLUAShield', 'PSWindowsContextMenuManager.Metadata',
            'ExplorerCommandHandler', 'ExtendedSubCommandsKey', 'DelegateExecute',
            'ProgrammaticAccessOnly', 'LegacyDisable') {
            if ($name) {
                Assert-Fails { $item | Set-WcmItemRegistryValue -Name $name -Kind String -Value data } 'managed by|unsupported item structure'
                Assert-Fails { $item | Remove-WcmItemRegistryValue -Name $name } 'managed by|unsupported item structure'
                Assert-Fails { $item | Get-WcmItemRegistryValue -Name $name } 'managed by|unsupported item structure'
            }
            else {
                Assert-Fails { $item | Set-WcmItemRegistryValue -Name $name -Kind String -Value data } 'null or empty'
            }
        }
        Assert-Fails { $item | Set-WcmItemRegistryValue -Name InvalidKind -Kind None -Value value } 'ValidateSet'
        Assert-Fails { $item | Set-WcmItemRegistryValue -Name InvalidString -Kind String -Value 42 } 'require a string'
        Assert-Fails { $item | Set-WcmItemRegistryValue -Name InvalidDWord -Kind DWord -Value ([long] 4294967296) } '32-bit integer'
        Assert-Fails { $item | Set-WcmItemRegistryValue -Name InvalidMultiString -Kind MultiString -Value one } 'string array'
        Assert-Fails { $item | Set-WcmItemRegistryValue -Name InvalidBinary -Kind Binary -Value @(1,2) } 'byte array'
        Assert-Fails { $item | Set-WcmItemRegistryValue -Name BadName -Kind String -Value ("Bad$([char]0)Value") } 'null characters'
        Assert-Equal (@($item | Get-WcmItemRegistryValue).Count) 0

        $stale = New-WcmItem -Target File -Key StaleValueItem -Name Command -Command command
        $stale | Remove-WcmItem
        $null = New-WcmItem -Target File -Type Group -Key StaleValueItem -Name Group
        Assert-Fails { $stale | Set-WcmItemRegistryValue -Name Extra -Kind String -Value value } 'type.*changed'
        Assert-Fails { $stale | Get-WcmItemRegistryValue } 'type.*changed'
    }

    It 'honors WhatIf and supports registry value operations by item path' {
        $item = New-WcmItem -Target Directory -Key ValuePreview -Name Preview -Command command
        $before = (Get-FixtureSnapshot) -join "\n"
        Set-WcmItemRegistryValue -Target Directory -Scope CurrentUser -LiteralKeyPath ValuePreview -Name PreviewValue -Kind DWord -Value 7 -WhatIf
        Assert-Equal ((Get-FixtureSnapshot) -join "\n") $before
        $null = Set-WcmItemRegistryValue -Target Directory -Scope CurrentUser -LiteralKeyPath ValuePreview -Name PreviewValue -Kind DWord -Value 7
        $before = (Get-FixtureSnapshot) -join "\n"
        Remove-WcmItemRegistryValue -Target Directory -Scope CurrentUser -LiteralKeyPath ValuePreview -Name PreviewValue -WhatIf
        Assert-Equal ((Get-FixtureSnapshot) -join "\n") $before
        Remove-WcmItemRegistryValue -Target Directory -Scope CurrentUser -LiteralKeyPath ValuePreview -Name PreviewValue
        Assert-Equal (@(Get-WcmItemRegistryValue -Target Directory -Scope CurrentUser -LiteralKeyPath ValuePreview).Count) 0
        Assert-Equal (Get-WcmItem -Target Directory -Scope CurrentUser -LiteralKeyPath ValuePreview).Name Preview
        Assert-Fails { Remove-WcmItemRegistryValue -Target Directory -Scope CurrentUser -LiteralKeyPath ValuePreview -Name Missing } 'does not exist'
    }

    It 'refuses unknown, delegated, mixed and externally referenced registrations' {
        $base = 'CurrentUser\*\shell'
        foreach ($name in 'Programmatic','Delegate','Handler','Mixed','External','List','Empty','Other') {
            Set-FixtureValue "$base\$name" '' Menu
            Set-FixtureValue "$base\$name\command" '' command
        }
        Set-FixtureValue "$base\Programmatic" ProgrammaticAccessOnly ''
        Set-FixtureValue "$base\Delegate\command" DelegateExecute '{test}'
        Set-FixtureValue "$base\Handler" ExplorerCommandHandler '{test}'
        Set-FixtureValue "$base\Mixed\shell" MUIVerb Mixed
        Set-FixtureValue "$base\External" ExtendedSubCommandsKey 'Elsewhere'
        Set-FixtureValue "$base\List" SubCommands 'a;b'
        Set-FixtureValue "$base\Empty\command" '' ''
        Set-FixtureValue "$base\Other" OtherValue keep
        Set-FixtureValue "$base\MetadataOnly" 'PSWindowsContextMenuManager.Metadata' '{"Project":"Tools"}'
        $saved = (Get-FixtureSnapshot) -join "\n"
        Assert-Equal (@(Get-WcmChildItem -Target File -Scope CurrentUser).Count) 1
        Assert-Equal (Get-WcmItemRegistryValue -Target File -Scope CurrentUser -LiteralKeyPath Other -Name OtherValue).Value keep
        foreach ($key in 'Programmatic','Delegate','Handler','Mixed','External','List','Empty','MetadataOnly') {
            Assert-Equal (Test-WcmKeyPath -Target File -Scope CurrentUser -LiteralKeyPath $key) $false
            Assert-Fails { Remove-WcmItem -Target File -LiteralKeyPath $key -Recurse } 'supported menu item'
            Assert-Fails { New-WcmItem -Target File -Key $key -Name X -Command X } 'already exists'
        }
        Assert-Equal ((Get-FixtureSnapshot) -join "\n") $saved
    }

    It 'keeps known children readable and refuses every destructive operation on a mixed group' {
        $group = New-WcmItem -Target File -Key Group -Name Group -Type Group
        $null = New-WcmItem -Target File -ParentLiteralKeyPath Group -Key OK -Name OK -Command ok
        Set-FixtureValue 'CurrentUser\*\shell\Group\shell\Foreign' keep untouched
        $saved = (Get-FixtureSnapshot) -join "\n"
        Assert-Equal (Get-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath Group).ChildCount 1
        Assert-Equal (Get-WcmChildItem -Target File -Scope CurrentUser -LiteralKeyPath Group).Key OK
        Assert-Fails { $group | Remove-WcmItem -Recurse } 'Unsupported child'
        Assert-Fails { $group | Copy-WcmItem -DestinationKeyPath Copy } 'Unsupported child'
        Assert-Fails { $group | Move-WcmItem -DestinationKeyPath Move } 'Unsupported child'
        Assert-Equal ((Get-FixtureSnapshot) -join "\n") $saved
    }

    It 'copies and moves complete subtrees with raw value kinds across targets and scopes' {
        $group = New-WcmItem -Target File -Key Group -Name Group -Type Group
        $null = New-WcmItem -Target File -ParentLiteralKeyPath Group -Key Child -Name Child -Command child -Metadata @{Color='blue'}
        Set-FixtureValue 'CurrentUser\*\shell\Group\shell\Child\command' '' '%SystemRoot%\tool.exe "%1"' ExpandString
        Assert-Fails { $group | Remove-WcmItem } 'Recurse'
        Assert-Fails { $group | Move-WcmItem -DestinationKeyPath 'Group\Below' } 'inside'
        $copy = $group | Copy-WcmItem -DestinationTarget Drive -DestinationScope LocalMachine -DestinationKeyPath Copy
        Assert-Equal $copy.Scope LocalMachine
        Assert-Equal $copy.ChildCount 1
        $moved = $copy | Move-WcmItem -DestinationKeyPath Renamed
        $child = Get-WcmItem -Scope LocalMachine -Target Drive -LiteralKeyPath Renamed/Child
        Assert-Equal $child.Command '%SystemRoot%\tool.exe "%1"'
        Assert-Equal $child.Metadata.Color blue
        $h = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("$fixture\LocalMachine\Drive\shell\Renamed\shell\Child\command")
        try { Assert-Equal ($h.GetValueKind('').ToString()) ExpandString } finally { $h.Dispose() }
        $moved | Remove-WcmItem -Recurse
        Assert-Equal (@(Get-WcmChildItem -Target Drive -Scope LocalMachine).Count) 0
        Assert-Equal (Test-WcmGroupItem -Target File -Scope CurrentUser -LiteralKeyPath Group) $true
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

    It 'does not target machine-only registrations by default or inherit root-only flags into a submenu' {
        $null = New-WcmItem -Target File -Type Group -Key Parent -Name Parent
        $shift = New-WcmItem -Target File -Key Shift -Name Shift -Command cmd -Extended
        $machine = New-WcmItem -Target Drive -Scope LocalMachine -Key Machine -Name Machine -Command example
        Set-FixtureValue 'Effective\Drive\shell\Machine' '' Machine
        Set-FixtureValue 'Effective\Drive\shell\Machine\command' '' example
        $view = Get-WcmItem -Target Drive -LiteralKeyPath Machine
        $before = (Get-FixtureSnapshot) -join '|'
        Assert-Fails { $view | Remove-WcmItem } 'physical'
        Assert-Fails { Remove-WcmItem -Target Drive -LiteralKeyPath Machine } 'supported menu item'
        Assert-Fails { $shift | Move-WcmItem -DestinationKeyPath Parent/Shift } 'root-only'
        Assert-Equal ((Get-FixtureSnapshot) -join '|') $before
        $machine | Remove-WcmItem
        Assert-Equal (Test-WcmKeyPath -Scope LocalMachine -Target Drive -LiteralKeyPath Machine) $false
    }

    It 'rejects malformed or non-string stored metadata without losing raw data' {
        $item = New-WcmItem -Target File -Key A -Name A -Command a
        foreach ($json in '42','{"k":true}','{"k":"1","K":"2"}','{broken') {
            Set-FixtureValue 'CurrentUser\*\shell\A' 'PSWindowsContextMenuManager.Metadata' $json
            $before = (Get-FixtureSnapshot) -join "\n"
            Assert-Fails { $item | Remove-WcmItem } 'metadata'
            Assert-Equal ((Get-FixtureSnapshot) -join "\n") $before
        }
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

    It 'reads the legacy writer layout with empty markers and an executable child beside a commandless child' {
        $relative = 'CurrentUser\*\shell\file_utils'
        Set-FixtureValue $relative MUIVerb 'File utils'
        $path = "Registry::HKEY_CURRENT_USER\$fixture\$relative"
        $null = New-ItemProperty -LiteralPath $path -Name SubCommands
        $null = New-ItemProperty -LiteralPath $path -Name Extended
        Set-FixtureValue "$relative\shell\read_content" '' 'Read content'
        Set-FixtureValue "$relative\shell\read_content\command" '' 'reader "%1"'
        Set-FixtureValue "$relative\shell\nothing" '' 'Do nothing'
        Set-FixtureValue "$relative\shell\nothing\command" '' ''
        $group = Get-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath file_utils
        Assert-Equal $group.IsExtended $true
        Assert-Equal $group.ChildCount 1
        Assert-Equal (Get-WcmChildItem -Target File -Scope CurrentUser -LiteralKeyPath file_utils).Key read_content
        Assert-Fails { $group | Remove-WcmItem -Recurse } 'Unsupported child'
    }

    It 'rolls back both sides if a move fails after copying and beginning removal' {
        $group = New-WcmItem -Target File -Key Group -Name Group -Type Group
        $null = New-WcmItem -Target File -ParentLiteralKeyPath Group -Key Child -Name Child -Command child
        $before = (Get-FixtureSnapshot) -join '|'
        Mock -ModuleName PSWindowsContextMenuManager Remove-WcmTree {
            param($Tree)
            $child = $Tree.Children[0].Location
            $child.Store.DeleteLeaf("$($child.Path)\command")
            throw 'Injected interruption after source modification'
        }
        Assert-Fails { $group | Move-WcmItem -DestinationKeyPath NewName } 'Injected interruption'
        Assert-Equal ((Get-FixtureSnapshot) -join '|') $before
    }

    It 'allows one concurrent creator to win and preserves its complete command' {
        $null = New-WcmItem -Target Drive -Key Seed -Name Seed -Command example
        $barrier = [Threading.Barrier]::new(2)
        $workers = @()
        $async = @()
        $compete = {
            param($manifest, $anchor, $sync, $label)
            $ErrorActionPreference = 'Stop'
            $m = Import-Module $manifest -PassThru
            & $m {
                param($base)
                $script:stores = @{ CurrentUser = @{ Hive='CurrentUser'; Name='HKEY_CURRENT_USER'; Anchor="$base\CurrentUser" } }
            } $anchor
            if (!$sync.SignalAndWait(10000)) { throw 'Fixture synchronization timed out.' }
            try { (New-WcmItem -Target Drive -Key Claimed -Name $label -Command $label).Name }
            catch { 'collision' }
        }
        try {
            foreach ($label in 'writer1','writer2') {
                $worker = [powershell]::Create()
                $workers += $worker
                $null = $worker.AddScript($compete.ToString()).AddArgument($manifestPath).AddArgument($fixture).AddArgument($barrier).AddArgument($label)
                $async += $worker.BeginInvoke()
            }
            $results = @(for ($i=0; $i -lt $workers.Count; $i++) {
                if (!$async[$i].AsyncWaitHandle.WaitOne(20000)) { throw 'Concurrent creation timed out.' }
                $workers[$i].EndInvoke($async[$i])
            })
            Assert-Equal (@($results | Where-Object { $_ -eq 'collision' }).Count) 1
            $winner = Get-WcmItem -Target Drive -Scope CurrentUser -LiteralKeyPath Claimed
            Assert-Equal ($winner.Name -in 'writer1','writer2') $true
            Assert-Equal $winner.Command $winner.Name
            Assert-Equal ($results -contains $winner.Name) $true
        } finally {
            foreach ($worker in $workers) { $worker.Dispose() }
            $barrier.Dispose()
        }
    }

    It 'reports an unreadable child without treating a failed inspection as an empty group' {
        $group = New-WcmItem -Target File -Key Group -Name Group -Type Group
        $null = New-WcmItem -Target File -ParentLiteralKeyPath Group -Key Protected -Name Child -Command child
        $before = (Get-FixtureSnapshot) -join '|'
        Mock -ModuleName PSWindowsContextMenuManager Get-WcmShape { throw [UnauthorizedAccessException]::new('Fixture access denied') } -ParameterFilter { $KeyPath -eq 'Group\Protected' }
        Assert-Fails { Test-WcmKeyPath -Target File -Scope CurrentUser -LiteralKeyPath Group/Protected -ErrorAction Stop } 'access denied'
        Assert-Fails { $group | Remove-WcmItem -Recurse } 'access denied'
        Assert-Equal ((Get-FixtureSnapshot) -join '|') $before
    }

    It 'opens only validated item paths and keeps navigation separate from command execution' {
        $item = New-WcmItem -Target File -Key 'A [1]' -Name 'Example' -Command 'never-run'
        Mock -ModuleName PSWindowsContextMenuManager Open-WcmRegistryEditor { param($Path) $Path }
        $received = Invoke-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath 'A [1]'
        Assert-Equal $received ($item.RegistryPath.Substring('Registry::'.Length))
        Assert-Fails { Invoke-WcmItem -Target File -Scope CurrentUser -LiteralKeyPath Missing } 'supported menu item'
        Assert-MockCalled -ModuleName PSWindowsContextMenuManager Open-WcmRegistryEditor -Times 1 -Exactly -Scope It
    }

    It 'sets Regedit LastKey and starts a separate Registry Editor window' {
        $settingsPath = 'Software\Microsoft\Windows\CurrentVersion\Applets\Regedit'
        $settings = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($settingsPath, $true)
        $hadLastKey = $false
        $oldLastKey = $null
        $oldKind = [Microsoft.Win32.RegistryValueKind]::String
        if ($settings) {
            try {
                $hadLastKey = $settings.GetValueNames() -contains 'LastKey'
                if ($hadLastKey) {
                    $oldLastKey = $settings.GetValue(
                        'LastKey',
                        $null,
                        [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames
                    )
                    $oldKind = $settings.GetValueKind('LastKey')
                }
            }
            finally {
                $settings.Dispose()
            }
        }

        try {
            Mock -ModuleName PSWindowsContextMenuManager Start-Process { }
            & $module { Open-WcmRegistryEditor 'HKEY_CURRENT_USER\Software\Wcm.Test' }

            $settings = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($settingsPath)
            try {
                Assert-Equal (
                    $settings.GetValue('LastKey')
                ) 'Computer\HKEY_CURRENT_USER\Software\Wcm.Test'
            }
            finally {
                $settings.Dispose()
            }

            Assert-MockCalled -ModuleName PSWindowsContextMenuManager Start-Process -Times 1 -Exactly -Scope It -ParameterFilter {
                $FilePath -match '\\regedit\.exe$' -and $ArgumentList -eq '/m'
            }
        }
        finally {
            $settings = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($settingsPath)
            try {
                if ($hadLastKey) {
                    $settings.SetValue('LastKey', $oldLastKey, $oldKind)
                }
                else {
                    $settings.DeleteValue('LastKey', $false)
                }
                $settings.Flush()
            }
            finally {
                $settings.Dispose()
            }
        }
    }
}
