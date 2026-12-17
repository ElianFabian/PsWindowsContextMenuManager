param([string] $ModuleManifest)

# Tests for the .NET write API in Wcm.Windows (ContextMenuEditor, MenuItemChanges, MenuCondition,
# MenuKeyPath and MenuRegistryValues). Like the reader tests, they load only the assembly and
# point the API at a unique HKCU fixture.
Describe 'Wcm.Windows.ContextMenuEditor' {
    BeforeAll {
        $manifestPath = $ModuleManifest
        if (!$manifestPath) {
            $manifestPath = Join-Path (Split-Path $PSScriptRoot) 'PSWindowsContextMenuManager/PSWindowsContextMenuManager.psd1'
        }
        # Load only the assembly; see ContextMenuReader.Tests.ps1 for why the module is not imported.
        if (-not ('Wcm.Windows.ContextMenuEditor' -as [type])) {
            $framework = if ($PSVersionTable.PSEdition -eq 'Desktop') { 'net452' } else { 'netstandard2.0' }
            $assembly = Join-Path (Split-Path $manifestPath) "lib/$framework/Wcm.Windows.dll"
            if (-not (Test-Path -LiteralPath $assembly -PathType Leaf)) {
                throw "Wcm.Windows.dll was not found at '$assembly'. Run these tests through tests/Invoke-Tests.ps1, which builds the package."
            }
            Add-Type -Path $assembly -ErrorAction Stop
        }

        function Assert-Equal($Actual, $Expected) {
            if (![object]::Equals($Actual, $Expected)) { throw "Expected [$Expected], got [$Actual]." }
        }
        function Assert-Throws([type] $Type, [scriptblock] $Run, [string] $Pattern = '') {
            try { & $Run } catch {
                $exception = $_.Exception
                if ($exception -is [Management.Automation.MethodInvocationException] -and $exception.InnerException) {
                    $exception = $exception.InnerException
                }
                if ($exception -isnot $Type) { throw "Expected [$($Type.FullName)], got [$($exception.GetType().FullName)]: $($exception.Message)" }
                if ($Pattern -and $exception.Message -notmatch $Pattern) { throw "Unexpected message: $($exception.Message)" }
                return
            }
            throw "Expected an exception of type [$($Type.FullName)]."
        }
        function Get-Snapshot([string] $Relative = '') {
            $path = $fixture
            if ($Relative) { $path += "\$Relative" }
            $handle = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($path)
            if (!$handle) { return }
            try {
                "K|$Relative"
                foreach ($name in ($handle.GetValueNames() | Sort-Object)) {
                    "V|$name|$($handle.GetValueKind($name))|$($handle.GetValue($name, $null, 'DoNotExpandEnvironmentNames'))"
                }
                foreach ($child in ($handle.GetSubKeyNames() | Sort-Object)) {
                    $next = $child
                    if ($Relative) { $next = "$Relative\$child" }
                    Get-Snapshot $next
                }
            } finally { $handle.Dispose() }
        }
        function Get-RawValue([string] $Key, [string] $Name) {
            $handle = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("$fixture\$Key")
            if (!$handle) { return }
            try {
                if ($handle.GetValueNames() -notcontains $Name) { return }
                [pscustomobject]@{
                    Kind = $handle.GetValueKind($Name).ToString()
                    Data = $handle.GetValue($Name, $null, 'DoNotExpandEnvironmentNames')
                }
            } finally { $handle.Dispose() }
        }
        function Set-RawValue([string] $Key, [string] $Name, $Value, [string] $Kind = 'String') {
            $handle = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey("$fixture\$Key")
            try { $handle.SetValue($Name, $Value, $Kind) } finally { $handle.Dispose() }
        }
        # Adds or removes a deny rule for the current user on one fixture key. READ_CONTROL and
        # WRITE_DAC are never denied, so the rule can always be removed again.
        function Set-DenyRule([string] $Key, [string] $Rights, [bool] $Deny) {
            $rule = [Security.AccessControl.RegistryAccessRule]::new(
                [Security.Principal.WindowsIdentity]::GetCurrent().User, $Rights, 'Deny')
            $handle = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("$fixture\$Key", 'ReadWriteSubTree', 'ReadPermissions, ChangePermissions')
            try {
                $acl = $handle.GetAccessControl()
                if ($Deny) { $acl.AddAccessRule($rule) } else { $null = $acl.RemoveAccessRule($rule) }
                $handle.SetAccessControl($acl)
            } finally { $handle.Dispose() }
        }
        # Error text is localized, so access denied is recognized by its Win32 code.
        function Assert-AccessDenied([scriptblock] $Run) {
            try { $null = & $Run } catch {
                $exception = $_.Exception
                while ($exception -and $exception -isnot [ComponentModel.Win32Exception]) { $exception = $exception.InnerException }
                if (-not $exception -or $exception.NativeErrorCode -ne 5) { throw "Expected access denied, got: $($_.Exception.Message)" }
                return
            }
            throw 'Expected access denied.'
        }
        # Builds changes from a hashtable; only the listed properties are assigned.
        function New-Changes([hashtable] $Values) {
            $changes = [Wcm.Windows.MenuItemChanges]::new()
            foreach ($entry in $Values.GetEnumerator()) { $changes.($entry.Key) = $entry.Value }
            $changes
        }
        # Prepares and commits a change in one step.
        function Complete($Pending) {
            try { $Pending.Commit() } finally { $Pending.Dispose() }
        }
        function New-Command([string] $Key, [string] $Parent = $null, [string] $Scope = 'CurrentUser', [string] $Target = 'File') {
            Complete ($editor.PrepareCreate($Target, $Scope, $Parent, $Key, 'Command', (New-Changes @{ Name = $Key; Command = "$Key.exe" })))
        }
        function New-Group([string] $Key, [string] $Parent = $null, [string] $Scope = 'CurrentUser', [string] $Target = 'File') {
            Complete ($editor.PrepareCreate($Target, $Scope, $Parent, $Key, 'Group', (New-Changes @{ Name = $Key })))
        }
    }

    BeforeEach {
        $ErrorActionPreference = 'Stop'
        $fixture = 'Software\Wcm.Tests.' + [guid]::NewGuid().ToString('N')
        $handle = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($fixture)
        try { $handle.SetValue('FixtureOwner', $fixture) } finally { $handle.Dispose() }
        foreach ($scope in 'Effective','CurrentUser','LocalMachine') {
            [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey("$fixture\$scope").Dispose()
        }
        $roots = foreach ($scope in 'Effective','CurrentUser','LocalMachine') {
            [Wcm.Windows.MenuRegistryRoot]::new('CurrentUser', "$fixture\$scope")
        }
        $editor = [Wcm.Windows.ContextMenuEditor]::new($roots[0], $roots[1], $roots[2])
        $reader = [Wcm.Windows.ContextMenuReader]::new($roots[0], $roots[1], $roots[2])
        $prefix = "Registry::HKEY_CURRENT_USER\$fixture"
    }

    AfterEach {
        if ($fixture -cnotmatch '^Software\\Wcm\.Tests\.[0-9a-f]{32}$') { throw 'Refusing fixture cleanup outside the test prefix.' }
        $handle = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($fixture)
        try { Assert-Equal $handle.GetValue('FixtureOwner') $fixture } finally { $handle.Dispose() }
        [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($fixture)
    }

    It 'normalizes, joins and splits logical key paths' {
        Assert-Equal ([Wcm.Windows.MenuKeyPath]::Normalize('Tools/More\Deep')) 'Tools\More\Deep'
        Assert-Equal ([Wcm.Windows.MenuKeyPath]::Join($null, 'A [1]')) 'A [1]'
        Assert-Equal ([Wcm.Windows.MenuKeyPath]::Join('Tools/More', 'Deep')) 'Tools\More\Deep'
        Assert-Equal ([Wcm.Windows.MenuKeyPath]::GetParent('Tools\More\Deep')) 'Tools\More'
        Assert-Equal ([Wcm.Windows.MenuKeyPath]::GetParent('Tools')) ''
        Assert-Equal ([Wcm.Windows.MenuKeyPath]::GetLeaf('Tools/Deep')) 'Deep'
        foreach ($bad in '', ' ', '..', 'a\\b', "x$([char]0)y", ('x' * 256)) {
            Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuKeyPath]::Normalize($bad) } 'Invalid literal menu path'
        }
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuKeyPath]::Join('Tools', 'a\b') } 'single key segment'
    }

    It 'compiles conditions to AQS and validates them when created' {
        $png = [Wcm.Windows.MenuCondition]::Compare('FileExtension', 'Equal', '.png')
        $large = [Wcm.Windows.MenuCondition]::Compare('Size', 'GreaterThan', 1MB)
        Assert-Equal ([Wcm.Windows.MenuCondition]::AllOf(@($png, $large)).ToAqs()) '(System.FileExtension:=".png" AND System.Size:>1048576)'
        Assert-Equal ([Wcm.Windows.MenuCondition]::AnyOf(@($png)).Kind) 'Group'
        Assert-Equal $png.Kind 'Property'
        Assert-Equal ([Wcm.Windows.MenuCondition]::Compare('FileName', 'Equal', 'a "q".png').ToAqs()) 'System.FileName:="a ""q"".png"'
        $utc = [datetime]::SpecifyKind([datetime]'2026-01-02T03:04:05', 'Utc')
        Assert-Equal ([Wcm.Windows.MenuCondition]::Compare('DateModified', 'GreaterThan', $utc).ToAqs()) 'System.DateModified:>2026-01-02T03:04:05Z'
        $offset = [DateTimeOffset]::new([datetime]'2026-01-02T03:04:05', [TimeSpan]::FromHours(2))
        Assert-Equal ([Wcm.Windows.MenuCondition]::Compare('DateCreated', 'LessThanOrEqual', $offset).ToAqs()) 'System.DateCreated:<=2026-01-02T03:04:05+02:00'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuCondition]::Compare('Size', 'Contains', 10) } 'integer value'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuCondition]::Compare('Size', 'Equal', '10') } 'integer value'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuCondition]::Compare('FileName', 'Equal', 10) } 'string value'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuCondition]::Compare('DateCreated', 'StartsWith', $utc) } 'date comparison'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuCondition]::Compare('DateCreated', 'Equal', '2026-01-01') } 'DateTime'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuCondition]::Compare('FileName', 'Equal', "a$([char]0)") } 'null characters'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuCondition]::AllOf(@()) } 'one or more'
    }

    It 'converts additional value data for each supported kind' {
        Assert-Equal ([Wcm.Windows.MenuRegistryValues]::ToRegistryData('DWord', [uint32] 4294967295)) ([int] -1)
        Assert-Equal ([Wcm.Windows.MenuRegistryValues]::ToRegistryData('DWord', [long] 4294967295)) ([int] -1)
        Assert-Equal ([Wcm.Windows.MenuRegistryValues]::ToRegistryData('QWord', [uint64]::MaxValue)) ([long] -1)
        Assert-Equal ([Wcm.Windows.MenuRegistryValues]::ToRegistryData('QWord', 7)) ([long] 7)
        Assert-Equal ([Wcm.Windows.MenuRegistryValues]::ToRegistryData('ExpandString', '%TEMP%')) '%TEMP%'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuRegistryValues]::ToRegistryData('DWord', [long] 4294967296) } '32-bit'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuRegistryValues]::ToRegistryData('String', 5) } 'require a string'
        $withNull = [string[]]::new(2)
        $withNull[0] = 'a'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuRegistryValues]::ToRegistryData('MultiString', $withNull) } 'cannot be null'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuRegistryValues]::ToRegistryData('Binary', 'ab') } 'byte array'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuRegistryValues]::ToRegistryData('None', 'x') } 'Unsupported'
        foreach ($name in [Wcm.Windows.MenuRegistryValues]::ReservedNames) {
            Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuRegistryValues]::ValidateAdditionalName($name) }
        }
        Assert-Equal (@([Wcm.Windows.MenuRegistryValues]::SupportedKinds).Count) 6
    }

    It 'describes a pending change and writes nothing until it is committed' {
        $before = (Get-Snapshot) -join '|'
        $pending = $editor.PrepareCreate('File', 'CurrentUser', $null, 'Tool', 'Command', (New-Changes @{ Name = 'Tool'; Command = 'tool.exe' }))
        try {
            Assert-Equal $pending.Action 'Create menu Command'
            Assert-Equal $pending.Target "$prefix\CurrentUser\*\shell\Tool"
            Assert-Equal ((Get-Snapshot) -join '|') $before
        } finally { $pending.Dispose() }
        Assert-Equal ((Get-Snapshot) -join '|') $before
        Assert-Throws ([InvalidOperationException]) { $pending.Commit() } 'already'
    }

    It 'creates commands and groups with every property' {
        $condition = [Wcm.Windows.MenuCondition]::Compare('FileExtension', 'Equal', '.txt')
        $group = New-Group Tools
        Assert-Equal $group.Type.ToString() 'Group'
        Assert-Equal (Get-RawValue 'CurrentUser\*\shell\Tools' SubCommands).Data ''
        $changes = New-Changes @{
            Name = 'Launch'; Command = 'tool.exe "%1"'; IconPath = 'shell32.dll,5'
            SelectionMode = [Wcm.Windows.MenuSelectionMode]::PerItem; AppliesTo = $condition; ShowUacShield = $true
        }
        $item = Complete ($editor.PrepareCreate('File', 'CurrentUser', 'Tools', 'Launch', 'Command', $changes))
        Assert-Equal $item.KeyPath 'Tools\Launch'
        Assert-Equal $item.Command 'tool.exe "%1"'
        Assert-Equal $item.SelectionMode.ToString() 'PerItem'
        Assert-Equal $item.AppliesTo 'System.FileExtension:=".txt"'
        Assert-Equal $item.ShowUacShield $true
        Assert-Equal (Get-RawValue 'CurrentUser\*\shell\Tools\shell\Launch' MultiSelectModel).Data 'Document'
        $root = Complete ($editor.PrepareCreate('Drive', 'LocalMachine', '', 'Top', 'Command',
            (New-Changes @{ Name = 'Top'; Command = 'top'; Extended = $true; Position = [Wcm.Windows.MenuPosition]::Top })))
        Assert-Equal $root.IsExtended $true
        Assert-Equal $root.Position 'Top'
        Assert-Equal $root.RegistryPath "$prefix\LocalMachine\Drive\shell\Top"
        Assert-Equal $reader.GetItem('File', 'Tools', 'CurrentUser').ChildCount 1
    }

    It 'refuses invalid creations without writing' {
        $null = New-Group Tools
        $null = New-Command Leaf
        $before = (Get-Snapshot) -join '|'
        $command = { param($Values) New-Changes $Values }
        Assert-Throws ([ArgumentException]) { $editor.PrepareCreate('File', 'Effective', $null, 'X', 'Command', (& $command @{ Name = 'X'; Command = 'x' })) } 'physical'
        Assert-Throws ([ArgumentException]) { $editor.PrepareCreate('File', 'CurrentUser', $null, 'X', 'Command', (& $command @{ Name = 'X' })) } 'command line'
        Assert-Throws ([ArgumentException]) { $editor.PrepareCreate('File', 'CurrentUser', $null, 'X', 'Group', (& $command @{ Command = 'x' })) } 'name is required'
        Assert-Throws ([ArgumentException]) { $editor.PrepareCreate('File', 'CurrentUser', $null, 'open', 'Command', (& $command @{ Name = 'X'; Command = 'x' })) } 'reserved'
        Assert-Throws ([IO.IOException]) { $editor.PrepareCreate('File', 'CurrentUser', $null, 'Leaf', 'Command', (& $command @{ Name = 'X'; Command = 'x' })) } 'already exists'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareCreate('File', 'CurrentUser', 'Leaf', 'X', 'Command', (& $command @{ Name = 'X'; Command = 'x' })) } 'supported group'
        Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $editor.PrepareCreate('File', 'CurrentUser', 'Missing', 'X', 'Command', (& $command @{ Name = 'X'; Command = 'x' })) }
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareCreate('File', 'CurrentUser', 'Tools', 'X', 'Command', (& $command @{ Name = 'X'; Command = 'x'; Extended = $true })) } 'root items'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareCreate('File', 'CurrentUser', $null, 'G', 'Group', (& $command @{ Name = 'G'; Command = 'x' })) } 'command items'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareCreate('File', 'CurrentUser', $null, 'G', 'Group', (& $command @{ Name = 'G'; ShowUacShield = $true })) } 'command items'
        Assert-Throws ([ArgumentException]) { $editor.PrepareCreate('File', 'CurrentUser', $null, 'X', 'Command', (& $command @{ Name = ' '; Command = 'x' })) } 'must contain text'
        Assert-Throws ([ArgumentException]) { $editor.PrepareCreate('File', 'CurrentUser', $null, 'X', 'Command', (& $command @{ Name = 'X'; Command = "x$([char]0)" })) } 'null character'
        Assert-Equal ((Get-Snapshot) -join '|') $before
    }

    It 'updates only assigned properties, clears with null and keeps value kinds' {
        $null = New-Command Tool
        $key = 'CurrentUser\*\shell\Tool'
        $handle = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("$fixture\$key\command", $true)
        try { $handle.SetValue('', '%SystemRoot%\tool.exe', 'ExpandString') } finally { $handle.Dispose() }
        $item = Complete ($editor.PrepareUpdate('File', 'CurrentUser', 'Tool', (New-Changes @{ IconPath = 'a.ico'; Extended = $true; Command = '%SystemRoot%\other.exe' })))
        Assert-Equal $item.Name 'Tool'
        Assert-Equal $item.IconPath 'a.ico'
        Assert-Equal $item.IsExtended $true
        Assert-Equal (Get-RawValue "$key\command" '').Kind 'ExpandString'
        $item = Complete ($editor.PrepareUpdate('File', 'CurrentUser', 'Tool', (New-Changes @{ IconPath = ''; Extended = $false; Position = $null; AppliesTo = $null })))
        Assert-Equal $item.IconPath $null
        Assert-Equal $item.IsExtended $false
        Assert-Equal (Get-RawValue $key Icon) $null
        Assert-Equal (Get-RawValue $key Extended) $null
        $pending = $editor.PrepareUpdate('File', 'CurrentUser', 'Tool', (New-Changes @{ Name = 'Renamed' }))
        try { Assert-Equal $pending.Action 'Update menu properties' } finally { $pending.Dispose() }
        Assert-Equal $reader.GetItem('File', 'Tool', 'CurrentUser').Name 'Tool'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareUpdate('File', 'CurrentUser', 'Tool', (New-Changes @{ Name = 'X' }), 'Group') } 'has changed'
    }

    It 'resolves an effective-view item to the physical registration' {
        $null = New-Command User
        $null = New-Command Machine -Scope LocalMachine
        $item = Complete ($editor.PrepareUpdate('File', 'Effective', 'User', (New-Changes @{ Name = 'Changed' })))
        Assert-Equal $item.Scope.ToString() 'CurrentUser'
        $before = (Get-Snapshot) -join '|'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareRemove('File', 'Effective', 'Machine', $false, $null) } 'physical scope'
        Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $editor.PrepareRemove('File', 'CurrentUser', 'Machine', $false, $null) } 'supported menu item'
        Assert-Equal ((Get-Snapshot) -join '|') $before
        $null = Complete ($editor.PrepareRemove('File', 'LocalMachine', 'Machine', $false, $null))
        Assert-Equal $reader.TryGetItem('File', 'Machine', 'LocalMachine') $null
    }

    It 'removes items, requiring recursion for populated groups' {
        $null = New-Group Tools
        $null = New-Command Leaf 'Tools'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareRemove('File', 'CurrentUser', 'Tools', $false, $null) } 'Recurse'
        $pending = $editor.PrepareRemove('File', 'CurrentUser', 'Tools', $true, $null)
        Assert-Equal $pending.Action 'Remove menu item'
        $null = Complete $pending
        Assert-Equal $reader.TryGetItem('File', 'Tools', 'CurrentUser') $null
        Assert-Equal @(Get-Snapshot 'CurrentUser\*\shell').Count 1
    }

    It 'refuses to remove or transfer a group with an unsupported child' {
        $null = New-Group Tools
        $null = New-Command Known 'Tools'
        [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey("$fixture\CurrentUser\*\shell\Tools\shell\Foreign").Dispose()
        $before = (Get-Snapshot) -join '|'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareRemove('File', 'CurrentUser', 'Tools', $true, $null) } 'Unsupported child'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareCopy('File', 'CurrentUser', 'Tools', 'Copy', $null, $null, $null) } 'Unsupported child'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareMove('File', 'CurrentUser', 'Tools', 'Moved', $null, $null, $null) } 'Unsupported child'
        Assert-Equal ((Get-Snapshot) -join '|') $before
        # A commandless child, as an older writer left it, is not supported either.
        $null = New-Group Legacy
        Set-RawValue 'CurrentUser\*\shell\Legacy\shell\nothing' '' 'Do nothing'
        Set-RawValue 'CurrentUser\*\shell\Legacy\shell\nothing\command' '' ''
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareRemove('File', 'CurrentUser', 'Legacy', $true, $null) } 'Unsupported child'
    }

    It 'copies and moves subtrees with additional values across targets and scopes' {
        $null = New-Group Tools
        $null = New-Command Leaf 'Tools'
        $null = Complete ($editor.PrepareSetRegistryValue('File', 'CurrentUser', 'Tools\Leaf', 'Flags', 'Binary', ([byte[]] @(1, 2)), $null))
        $pending = $editor.PrepareCopy('File', 'CurrentUser', 'Tools', 'Copied', 'Drive', 'LocalMachine', $null)
        Assert-Equal $pending.Action 'Copy menu item'
        Assert-Equal $pending.Target "$prefix\CurrentUser\*\shell\Tools -> $prefix\LocalMachine\Drive\shell\Copied"
        $copy = Complete $pending
        Assert-Equal $copy.ChildCount 1
        Assert-Equal ($reader.GetItem('Drive', 'Copied\Leaf', 'LocalMachine').GetRegistryValue('Flags').Value -join ',') '1,2'
        $moved = Complete ($editor.PrepareMove('Drive', 'LocalMachine', 'Copied', 'Renamed', $null, $null, $null))
        Assert-Equal $moved.KeyPath 'Renamed'
        Assert-Equal $reader.TryGetItem('Drive', 'Copied', 'LocalMachine') $null
        Assert-Equal $reader.GetItem('File', 'Tools\Leaf', 'CurrentUser').Name 'Leaf'
    }

    It 'refuses invalid transfers without writing' {
        $null = New-Group Tools
        $null = New-Command Shift
        $null = Complete ($editor.PrepareUpdate('File', 'CurrentUser', 'Shift', (New-Changes @{ Extended = $true })))
        $before = (Get-Snapshot) -join '|'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareMove('File', 'CurrentUser', 'Tools', 'Tools\Inside', $null, $null, $null) } 'inside'
        Assert-Throws ([IO.IOException]) { $editor.PrepareCopy('File', 'CurrentUser', 'Tools', 'Shift', $null, $null, $null) } 'already exists'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareMove('File', 'CurrentUser', 'Shift', 'Tools\Shift', $null, $null, $null) } 'root-only'
        Assert-Throws ([ArgumentException]) { $editor.PrepareCopy('File', 'CurrentUser', 'Tools', 'Copy', $null, 'Effective', $null) } 'physical'
        Assert-Equal ((Get-Snapshot) -join '|') $before
    }

    It 'sets and removes additional registry values' {
        $null = New-Command Tool
        $pending = $editor.PrepareSetRegistryValue('File', 'CurrentUser', 'Tool', 'CommandFlags', 'DWord', ([uint32] 0x20), $null)
        Assert-Equal $pending.Action 'Set additional registry value'
        Assert-Equal $pending.Target "$prefix\CurrentUser\*\shell\Tool [CommandFlags]"
        $value = Complete $pending
        Assert-Equal $value.Kind.ToString() 'DWord'
        Assert-Equal $value.Value ([uint32] 32)
        Assert-Equal $value.Type.ToString() 'Command'
        Assert-Throws ([ArgumentException]) { $editor.PrepareSetRegistryValue('File', 'CurrentUser', 'Tool', 'Icon', 'String', 'x', $null) } 'managed by'
        Assert-Throws ([ArgumentException]) { $editor.PrepareSetRegistryValue('File', 'CurrentUser', 'Tool', 'Other', 'DWord', 'x', $null) } '32-bit'
        Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $editor.PrepareRemoveRegistryValue('File', 'CurrentUser', 'Tool', 'Missing', $null) } 'does not exist'
        $null = Complete ($editor.PrepareRemoveRegistryValue('File', 'CurrentUser', 'Tool', 'CommandFlags', $null))
        Assert-Equal $reader.GetItem('File', 'Tool', 'CurrentUser').AdditionalValues.Count 0
    }

    It 'reads registry values from an item snapshot' {
        $null = New-Command Tool
        $null = Complete ($editor.PrepareSetRegistryValue('File', 'CurrentUser', 'Tool', 'b', 'String', 'B', $null))
        $null = Complete ($editor.PrepareSetRegistryValue('File', 'CurrentUser', 'Tool', 'A', 'QWord', ([long] -1), $null))
        $item = $reader.GetItem('File', 'Tool', 'CurrentUser')
        Assert-Equal (@($item.GetRegistryValues()).Name -join ',') 'A,b'
        Assert-Equal $item.GetRegistryValue('a').Value ([uint64]::MaxValue)
        Assert-Throws ([ArgumentException]) { $item.GetRegistryValue('MUIVerb') } 'managed by'
        Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $item.GetRegistryValue('Missing') } 'does not exist'
    }

    It 'refuses to change or replace registrations outside the supported layouts' {
        $base = 'CurrentUser\*\shell'
        foreach ($name in 'Programmatic','Delegate','Handler','Mixed','External','List','Empty','Shield') {
            Set-RawValue "$base\$name" '' Menu
            Set-RawValue "$base\$name\command" '' command
        }
        Set-RawValue "$base\Programmatic" ProgrammaticAccessOnly ''
        Set-RawValue "$base\Delegate\command" DelegateExecute '{test}'
        Set-RawValue "$base\Handler" ExplorerCommandHandler '{test}'
        Set-RawValue "$base\Mixed\shell" MUIVerb Mixed
        Set-RawValue "$base\External" ExtendedSubCommandsKey 'Elsewhere'
        Set-RawValue "$base\List" SubCommands 'a;b'
        Set-RawValue "$base\Empty\command" '' ''
        Set-RawValue "$base\Shield" HasLUAShield 'unexpected data'
        $before = (Get-Snapshot) -join '|'
        foreach ($key in 'Programmatic','Delegate','Handler','Mixed','External','List','Empty','Shield') {
            Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $editor.PrepareRemove('File', 'CurrentUser', $key, $true, $null) } 'supported menu item'
            Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $editor.PrepareUpdate('File', 'CurrentUser', $key, (New-Changes @{ Name = 'X' }), $null) } 'supported menu item'
            Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $editor.PrepareSetRegistryValue('File', 'CurrentUser', $key, 'Extra', 'String', 'x', $null) } 'supported menu item'
            Assert-Throws ([IO.IOException]) { $editor.PrepareCreate('File', 'CurrentUser', $null, $key, 'Command', (New-Changes @{ Name = 'X'; Command = 'x' })) } 'already exists'
        }
        Assert-Equal ((Get-Snapshot) -join '|') $before
    }

    It 'refuses a change when the item type no longer matches the caller''s snapshot' {
        $null = New-Command Item
        $before = (Get-Snapshot) -join '|'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareRemove('File', 'CurrentUser', 'Item', $true, 'Group') } 'has changed'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareCopy('File', 'CurrentUser', 'Item', 'Copy', $null, $null, 'Group') } 'has changed'
        Assert-Throws ([InvalidOperationException]) { $editor.PrepareSetRegistryValue('File', 'CurrentUser', 'Item', 'Extra', 'String', 'x', 'Group') } 'has changed'
        Assert-Throws ([InvalidOperationException]) { $reader.GetItem('File', 'Item', 'CurrentUser', 'Group') } 'has changed'
        Assert-Equal ((Get-Snapshot) -join '|') $before
    }

    It 'writes the UAC shield marker as an empty string and rejects reserved verbs in any case' {
        $item = Complete ($editor.PrepareCreate('File', 'CurrentUser', $null, 'Shielded', 'Command', (New-Changes @{ Name = 'S'; Command = 's'; ShowUacShield = $true })))
        Assert-Equal $item.ShowUacShield $true
        $raw = Get-RawValue 'CurrentUser\*\shell\Shielded' HasLUAShield
        Assert-Equal $raw.Kind 'String'
        Assert-Equal $raw.Data ''
        $item = Complete ($editor.PrepareUpdate('File', 'CurrentUser', 'Shielded', (New-Changes @{ ShowUacShield = $false }), $null))
        Assert-Equal $item.ShowUacShield $false
        Assert-Equal (Get-RawValue 'CurrentUser\*\shell\Shielded' HasLUAShield) $null
        foreach ($key in 'Open', 'eDiT', 'command', 'SHELLEX') {
            Assert-Throws ([ArgumentException]) { $editor.PrepareCreate('File', 'CurrentUser', $null, $key, 'Command', (New-Changes @{ Name = 'X'; Command = 'x' })) } 'reserved Shell verb'
        }
        Assert-Equal (New-Command EditCustom).Key 'EditCustom'
    }

    It 'preserves every value kind, including an expandable command, across copy and move' {
        $null = New-Group Group
        $null = New-Command Child 'Group'
        Set-RawValue 'CurrentUser\*\shell\Group\shell\Child\command' '' '%SystemRoot%\tool.exe "%1"' ExpandString
        $values = @(
            @{ Name = 'S'; Kind = 'String'; Value = 'literal' }
            @{ Name = 'E'; Kind = 'ExpandString'; Value = '%SystemRoot%' }
            @{ Name = 'D'; Kind = 'DWord'; Value = [uint32] 4294967295 }
            @{ Name = 'Q'; Kind = 'QWord'; Value = [uint64]::MaxValue }
            @{ Name = 'M'; Kind = 'MultiString'; Value = [string[]] @('one', 'two') }
            @{ Name = 'B'; Kind = 'Binary'; Value = [byte[]] @(0, 127, 255) }
        )
        foreach ($entry in $values) {
            $null = Complete ($editor.PrepareSetRegistryValue('File', 'CurrentUser', 'Group\Child', $entry.Name, $entry.Kind, $entry.Value, $null))
        }
        $null = Complete ($editor.PrepareCopy('File', 'CurrentUser', 'Group', 'Copy', 'Drive', 'LocalMachine', $null))
        $null = Complete ($editor.PrepareMove('Drive', 'LocalMachine', 'Copy', 'Moved', $null, $null, $null))
        $moved = 'LocalMachine\Drive\shell\Moved\shell\Child'
        Assert-Equal (Get-RawValue "$moved\command" '').Kind 'ExpandString'
        Assert-Equal $reader.GetItem('Drive', 'Moved\Child', 'LocalMachine').Command '%SystemRoot%\tool.exe "%1"'
        foreach ($entry in $values) {
            $source = Get-RawValue 'CurrentUser\*\shell\Group\shell\Child' $entry.Name
            $copied = Get-RawValue $moved $entry.Name
            Assert-Equal $copied.Kind $entry.Kind
            Assert-Equal (@($copied.Data) -join ',') (@($source.Data) -join ',')
        }
        Assert-Equal $reader.TryGetItem('Drive', 'Copy', 'LocalMachine') $null
    }

    It 'rolls back both sides if a move fails while removing the source' {
        $null = New-Group Group
        $null = New-Command Child 'Group'
        $before = (Get-Snapshot) -join '|'
        # The move copies and verifies the tree, then removes the source bottom-up: it deletes
        # Child\command and then fails on Child, which the current user may not delete.
        $child = 'CurrentUser\*\shell\Group\shell\Child'
        Set-DenyRule $child 'Delete' $true
        try {
            $pending = $editor.PrepareMove('File', 'CurrentUser', 'Group', 'NewName', $null, $null, $null)
            try { Assert-AccessDenied { $pending.Commit() } } finally { $pending.Dispose() }
        }
        finally { Set-DenyRule $child 'Delete' $false }
        Assert-Equal ((Get-Snapshot) -join '|') $before
    }

    It 'lets exactly one of two concurrent creators win and keeps its complete command' {
        $barrier = [Threading.Barrier]::new(2)
        $workers = @()
        $async = @()
        $compete = {
            param($editor, $changes, $sync)
            if (!$sync.SignalAndWait(10000)) { throw 'Worker synchronization timed out.' }
            try {
                $pending = $editor.PrepareCreate('Drive', 'CurrentUser', $null, 'Claimed', 'Command', $changes)
                try { $pending.Commit().Name } finally { $pending.Dispose() }
            }
            catch { 'collision' }
        }
        try {
            foreach ($label in 'writer1', 'writer2') {
                $worker = [powershell]::Create()
                $workers += $worker
                $own = [Wcm.Windows.ContextMenuEditor]::new($roots[0], $roots[1], $roots[2])
                $null = $worker.AddScript($compete.ToString()).AddArgument($own).AddArgument((New-Changes @{ Name = $label; Command = $label })).AddArgument($barrier)
                $async += $worker.BeginInvoke()
            }
            $results = @(for ($i = 0; $i -lt $workers.Count; $i++) {
                if (!$async[$i].AsyncWaitHandle.WaitOne(20000)) { throw 'Concurrent creation timed out.' }
                $workers[$i].EndInvoke($async[$i])
            })
            Assert-Equal (@($results | Where-Object { $_ -eq 'collision' }).Count) 1
            $winner = $reader.GetItem('Drive', 'Claimed', 'CurrentUser')
            Assert-Equal ($winner.Name -in 'writer1', 'writer2') $true
            Assert-Equal $winner.Command $winner.Name
            Assert-Equal ($results -contains $winner.Name) $true
        }
        finally {
            foreach ($worker in $workers) { $worker.Dispose() }
            $barrier.Dispose()
        }
    }

    It 'reports an unreadable child as access denied instead of skipping it' {
        $null = New-Group Group
        $null = New-Command Protected 'Group'
        $before = (Get-Snapshot) -join '|'
        $protected = 'CurrentUser\*\shell\Group\shell\Protected'
        Set-DenyRule $protected 'QueryValues, EnumerateSubKeys' $true
        try {
            Assert-AccessDenied { $reader.TryGetItem('File', 'Group\Protected', 'CurrentUser') }
            Assert-AccessDenied { $reader.GetItem('File', 'Group', 'CurrentUser') }
            Assert-AccessDenied { $reader.GetChildItems('File', 'Group', 'CurrentUser', 1) }
            Assert-AccessDenied { $editor.PrepareRemove('File', 'CurrentUser', 'Group', $true, $null) }
        }
        finally { Set-DenyRule $protected 'QueryValues, EnumerateSubKeys' $false }
        Assert-Equal ((Get-Snapshot) -join '|') $before
    }

    It 'sets Regedit LastKey and prepares a separate Registry Editor window' {
        $settingsPath = 'Software\Microsoft\Windows\CurrentVersion\Applets\Regedit'
        $settings = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($settingsPath)
        try {
            $hadLastKey = $settings.GetValueNames() -contains 'LastKey'
            if ($hadLastKey) {
                $oldLastKey = $settings.GetValue('LastKey', $null, 'DoNotExpandEnvironmentNames')
                $oldKind = $settings.GetValueKind('LastKey')
            }
        } finally { $settings.Dispose() }
        try {
            # Exercise the launcher without starting Regedit: set LastKey and inspect the process.
            [Wcm.Windows.RegistryEditorLauncher]::SetLastKey('Registry::HKEY_CURRENT_USER\Software\Wcm.Test')
            $settings = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($settingsPath)
            try { Assert-Equal $settings.GetValue('LastKey') 'Computer\HKEY_CURRENT_USER\Software\Wcm.Test' } finally { $settings.Dispose() }
            Assert-Throws ([ArgumentException]) { [Wcm.Windows.RegistryEditorLauncher]::SetLastKey('HKCU:\Software') } 'HKEY root'
            $startInfo = [Wcm.Windows.RegistryEditorLauncher]::CreateStartInfo()
            Assert-Equal ($startInfo.FileName -match '\\regedit\.exe$') $true
            Assert-Equal $startInfo.Arguments '/m'
        }
        finally {
            $settings = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($settingsPath)
            try {
                if ($hadLastKey) { $settings.SetValue('LastKey', $oldLastKey, $oldKind) }
                else { $settings.DeleteValue('LastKey', $false) }
            } finally { $settings.Dispose() }
        }
    }
}
