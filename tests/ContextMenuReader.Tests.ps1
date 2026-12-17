param([string] $ModuleManifest)

# Tests for the read-only .NET API in Wcm.Windows. Fixtures are written directly to the
# registry (not through the cmdlets) under a unique HKCU key that the reader is pointed at.
Describe 'Wcm.Windows.ContextMenuReader' {
    BeforeAll {
        $manifestPath = $ModuleManifest
        if (!$manifestPath) {
            $manifestPath = Join-Path (Split-Path $PSScriptRoot) 'PSWindowsContextMenuManager/PSWindowsContextMenuManager.psd1'
        }
        # Load only the Wcm.Windows assembly. Importing the module here as well would bind its
        # PowerShell argument-completer class to this import on Windows PowerShell 5.1, and the
        # module tests that run later in the same process would complete against the wrong state.
        if (-not ('Wcm.Windows.ContextMenuReader' -as [type])) {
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
                # .NET method calls from PowerShell wrap the exception in MethodInvocationException.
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
        function Set-Value($Key, $Name, $Value, $Kind = 'String') {
            $handle = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey("$fixture\$Key")
            try { $handle.SetValue($Name, $Value, $Kind) } finally { $handle.Dispose() }
        }
        function New-Key($Key) {
            [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey("$fixture\$Key").Dispose()
        }
        # Writes a supported command: verb key with its label, plus command\(Default).
        function New-Command($Key, $Name, $Command = 'tool.exe "%1"') {
            Set-Value $Key '' $Name
            Set-Value "$Key\command" '' $Command
        }
        # Writes a supported group: MUIVerb, empty SubCommands and an empty shell container.
        function New-Group($Key, $Name) {
            Set-Value $Key MUIVerb $Name
            Set-Value $Key SubCommands ''
            New-Key "$Key\shell"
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
    }

    BeforeEach {
        $ErrorActionPreference = 'Stop'
        $fixture = 'Software\Wcm.Tests.' + [guid]::NewGuid().ToString('N')
        $handle = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($fixture)
        try { $handle.SetValue('FixtureOwner', $fixture) } finally { $handle.Dispose() }
        foreach ($scope in 'Effective','CurrentUser','LocalMachine') { New-Key $scope }
        $roots = @{}
        foreach ($scope in 'Effective','CurrentUser','LocalMachine') {
            $roots[$scope] = [Wcm.Windows.MenuRegistryRoot]::new('CurrentUser', "$fixture\$scope")
        }
        $reader = [Wcm.Windows.ContextMenuReader]::new($roots.Effective, $roots.CurrentUser, $roots.LocalMachine)
        $prefix = "Registry::HKEY_CURRENT_USER\$fixture"
    }

    AfterEach {
        if ($fixture -cnotmatch '^Software\\Wcm\.Tests\.[0-9a-f]{32}$') { throw 'Refusing fixture cleanup outside the test prefix.' }
        $handle = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($fixture)
        try { Assert-Equal $handle.GetValue('FixtureOwner') $fixture } finally { $handle.Dispose() }
        [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($fixture)
    }

    It 'describes the standard roots and validates custom ones' {
        Assert-Equal ([Wcm.Windows.MenuRegistryRoot]::ClassesRoot.ProviderPath) 'Registry::HKEY_CLASSES_ROOT'
        Assert-Equal ([Wcm.Windows.MenuRegistryRoot]::CurrentUserClasses.ProviderPath) 'Registry::HKEY_CURRENT_USER\Software\Classes'
        Assert-Equal ([Wcm.Windows.MenuRegistryRoot]::LocalMachineClasses.ProviderPath) 'Registry::HKEY_LOCAL_MACHINE\Software\Classes'
        Assert-Equal ([Wcm.Windows.MenuRegistryRoot]::new('Users', '\S-1-5-21\Software\Classes\').ProviderPath) 'Registry::HKEY_USERS\S-1-5-21\Software\Classes'
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuRegistryRoot]::new('CurrentUser', 'Software\..\Classes') }
        Assert-Throws ([ArgumentException]) { [Wcm.Windows.MenuRegistryRoot]::new('CurrentUser', 'Software\\Classes') }
        Assert-Throws ([ArgumentOutOfRangeException]) { [Wcm.Windows.MenuRegistryRoot]::new('PerformanceData', 'x') }
        Assert-Throws ([ArgumentNullException]) { [Wcm.Windows.ContextMenuReader]::new($null, $roots.CurrentUser, $roots.LocalMachine) }
        $null = [Wcm.Windows.ContextMenuReader]::new()
    }

    It 'maps every target to its class key and reports its registry path' {
        $classes = [ordered]@{ File = '*'; Directory = 'Directory'; Desktop = 'Directory\Background'; Drive = 'Drive' }
        foreach ($entry in $classes.GetEnumerator()) {
            New-Command "CurrentUser\$($entry.Value)\shell\Demo" "Demo $($entry.Key)"
            $item = $reader.GetItem($entry.Key, 'Demo', 'CurrentUser')
            Assert-Equal $item.Target.ToString() $entry.Key
            Assert-Equal $item.Scope.ToString() 'CurrentUser'
            Assert-Equal $item.Name "Demo $($entry.Key)"
            Assert-Equal $item.RegistryPath "$prefix\CurrentUser\$($entry.Value)\shell\Demo"
        }
    }

    It 'reads every command property' {
        $key = 'CurrentUser\*\shell\Edit'
        New-Command $key 'Edit file' '"C:\A B.exe" "%1"'
        Set-Value $key Icon 'shell32.dll,5'
        Set-Value $key Position Top
        Set-Value $key Extended ''
        Set-Value $key AppliesTo 'System.FileExtension:=".txt"'
        Set-Value $key HasLUAShield ''
        Set-Value $key MultiSelectModel Player
        Set-Value $key NoWorkingDirectory ''
        Set-Value $key CommandFlags 32 DWord
        $item = $reader.GetItem('File', 'Edit', 'CurrentUser')
        Assert-Equal $item.Type.ToString() 'Command'
        Assert-Equal $item.Key 'Edit'
        Assert-Equal $item.KeyPath 'Edit'
        Assert-Equal $item.ParentKeyPath ''
        Assert-Equal $item.Name 'Edit file'
        Assert-Equal $item.Command '"C:\A B.exe" "%1"'
        Assert-Equal $item.IconPath 'shell32.dll,5'
        Assert-Equal $item.Position 'Top'
        Assert-Equal $item.AppliesTo 'System.FileExtension:=".txt"'
        Assert-Equal $item.IsExtended $true
        Assert-Equal $item.ShowUacShield $true
        Assert-Equal $item.SelectionMode.ToString() 'Batch'
        Assert-Equal $item.ChildCount 0
        # Values that are not item properties are exposed with their kind; names are case-insensitive.
        Assert-Equal (($item.AdditionalValues.Keys | Sort-Object) -join ',') 'CommandFlags,NoWorkingDirectory'
        Assert-Equal $item.AdditionalValues['commandflags'].Kind.ToString() 'DWord'
        Assert-Equal $item.AdditionalValues['CommandFlags'].Data 32
        Assert-Equal $item.AdditionalValues['NoWorkingDirectory'].Kind.ToString() 'String'
    }

    It 'leaves optional command properties empty and maps each selection model' {
        New-Command 'CurrentUser\*\shell\Plain' Plain
        $plain = $reader.GetItem('File', 'Plain', 'CurrentUser')
        Assert-Equal $plain.IconPath $null
        Assert-Equal $plain.Position $null
        Assert-Equal $plain.AppliesTo $null
        Assert-Equal $plain.IsExtended $false
        Assert-Equal $plain.ShowUacShield $false
        Assert-Equal $plain.SelectionMode $null
        Assert-Equal $plain.AdditionalValues.Count 0
        # The Shell compares these values case-insensitively, and so does the classifier.
        foreach ($case in @(@('Single', 'Single'), @('player', 'Batch'), @('DOCUMENT', 'PerItem'))) {
            Set-Value 'CurrentUser\*\shell\Plain' MultiSelectModel $case[0]
            Assert-Equal $reader.GetItem('File', 'Plain', 'CurrentUser').SelectionMode.ToString() $case[1]
        }
        Set-Value 'CurrentUser\*\shell\Plain' Position bottom
        Assert-Equal $reader.GetItem('File', 'Plain', 'CurrentUser').Position 'bottom'
    }

    It 'reads nested groups and counts only supported children' {
        New-Group 'CurrentUser\*\shell\Tools' 'My tools'
        Set-Value 'CurrentUser\*\shell\Tools' Extended ''
        New-Command 'CurrentUser\*\shell\Tools\shell\A [1]' Leaf
        New-Group 'CurrentUser\*\shell\Tools\shell\More' More
        New-Command 'CurrentUser\*\shell\Tools\shell\More\shell\Deep' Deep
        Set-Value 'CurrentUser\*\shell\Tools\shell\Foreign' keep untouched
        $group = $reader.GetItem('File', 'Tools', 'CurrentUser')
        Assert-Equal $group.Type.ToString() 'Group'
        Assert-Equal $group.Name 'My tools'
        Assert-Equal $group.Command $null
        Assert-Equal $group.SelectionMode $null
        Assert-Equal $group.IsExtended $true
        Assert-Equal $group.ChildCount 2
        $deep = $reader.GetItem('File', 'Tools/More/Deep', 'CurrentUser')
        Assert-Equal $deep.KeyPath 'Tools\More\Deep'
        Assert-Equal $deep.ParentKeyPath 'Tools\More'
        Assert-Equal $deep.Key 'Deep'
        Assert-Equal $deep.RegistryPath "$prefix\CurrentUser\*\shell\Tools\shell\More\shell\Deep"
        Assert-Equal $deep.IsExtended $false
    }

    It 'lists children by depth and treats a command path as a single item' {
        New-Group 'CurrentUser\*\shell\Tools' Tools
        New-Command 'CurrentUser\*\shell\Tools\shell\Leaf' Leaf
        New-Group 'CurrentUser\*\shell\Tools\shell\More' More
        New-Command 'CurrentUser\*\shell\Tools\shell\More\shell\Deep' Deep
        New-Command 'CurrentUser\*\shell\Top' Top
        $roots = @($reader.GetChildItems('File', $null, 'CurrentUser', 1))
        Assert-Equal (($roots.KeyPath | Sort-Object) -join ',') 'Tools,Top'
        Assert-Equal (@($reader.GetChildItems('File', 'Tools', 'CurrentUser', 1)).KeyPath -join ',') 'Tools\Leaf,Tools\More'
        # Recursion lists a parent before its descendants.
        Assert-Equal (@($reader.GetChildItems('File', 'Tools', 'CurrentUser', 2)).KeyPath -join ',') 'Tools\Leaf,Tools\More,Tools\More\Deep'
        Assert-Equal (@($reader.GetChildItems('File', $null, 'CurrentUser', 3)).Count) 5
        Assert-Equal (@($reader.GetChildItems('File', 'Top', 'CurrentUser', 1)).KeyPath -join ',') 'Top'
        Assert-Equal (@($reader.GetChildItems('Drive', $null, 'CurrentUser', 1)).Count) 0
        Assert-Throws ([ArgumentOutOfRangeException]) { $reader.GetChildItems('File', $null, 'CurrentUser', 0) }
        Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $reader.GetChildItems('File', 'Missing', 'CurrentUser', 1) }
    }

    It 'reads each scope from its own root and defaults to the effective view' {
        New-Command 'CurrentUser\Directory\shell\User' User
        New-Command 'LocalMachine\Directory\shell\Machine' Machine
        New-Command 'Effective\Directory\shell\Merged' Merged
        Assert-Equal $reader.GetItem('Directory', 'Merged').Scope.ToString() 'Effective'
        Assert-Equal $reader.GetItem('Directory', 'Merged').RegistryPath "$prefix\Effective\Directory\shell\Merged"
        Assert-Equal $reader.GetItem('Directory', 'Machine', 'LocalMachine').Name Machine
        Assert-Equal (@($reader.GetChildItems('Directory')).KeyPath -join ',') 'Merged'
        Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $reader.GetItem('Directory', 'Machine', 'CurrentUser') } 'CurrentUser\\Directory\\shell\\Machine'
        Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $reader.GetItem('Directory', 'User') }
    }

    It 'rejects invalid logical paths' {
        foreach ($path in '', ' ', 'A\\B', 'A/./B', '../A', "A$([char]1)", ('x' * 256)) {
            Assert-Throws ([ArgumentException]) { $reader.GetItem('File', $path, 'CurrentUser') } 'menu'
        }
    }

    It 'skips and refuses registrations outside the supported layouts' {
        $base = 'CurrentUser\*\shell'
        foreach ($name in 'Programmatic','Delegate','Handler','Mixed','External','List','Empty','Legacy','Position','Shield','Model','Condition','Label') {
            New-Command "$base\$name" $name
        }
        Set-Value "$base\Programmatic" ProgrammaticAccessOnly ''
        Set-Value "$base\Delegate\command" DelegateExecute '{test}'
        Set-Value "$base\Handler" ExplorerCommandHandler '{test}'
        Set-Value "$base\Mixed\shell" MUIVerb Mixed
        Set-Value "$base\External" ExtendedSubCommandsKey 'Elsewhere'
        Set-Value "$base\List" SubCommands 'a;b'
        Set-Value "$base\Empty\command" '' ''
        Set-Value "$base\Legacy" LegacyDisable ''
        Set-Value "$base\Position" Position Middle
        Set-Value "$base\Shield" HasLUAShield 'yes'
        Set-Value "$base\Model" MultiSelectModel Many
        Set-Value "$base\Condition" AppliesTo 'AQS' ExpandString
        Set-Value "$base\Label" '' '   '
        Set-Value "$base\MetadataOnly" 'PSWindowsContextMenuManager.Metadata' '{"Project":"Tools"}'
        New-Group "$base\Group" Group
        Set-Value "$base\Group\shell" Unexpected value
        New-Group "$base\Nested" Nested
        New-Command "$base\Nested\shell\Child" Child
        Set-Value "$base\Nested\shell\Child" Position Top
        New-Command "$base\Supported" Supported
        Set-Value "$base\Supported" OtherValue keep
        Set-Value "$base\Supported" Count 7 DWord

        Assert-Equal (@($reader.GetChildItems('File', $null, 'CurrentUser', 1)).KeyPath -join ',') 'Nested,Supported'
        Assert-Equal $reader.GetItem('File', 'Nested', 'CurrentUser').ChildCount 0
        foreach ($key in 'Programmatic','Delegate','Handler','Mixed','External','List','Empty','Legacy','Position','Shield','Model','Condition','Label','MetadataOnly','Group','Nested\Child') {
            Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $reader.GetItem('File', $key, 'CurrentUser') }
        }
    }

    It 'does not resolve a path through a command or an unsupported parent' {
        New-Command 'CurrentUser\*\shell\Cmd' Cmd
        New-Command 'CurrentUser\*\shell\Cmd\shell\Child' Child
        Set-Value 'CurrentUser\*\shell\Unknown\shell\Child' '' Child
        Set-Value 'CurrentUser\*\shell\Unknown\shell\Child\command' '' child
        Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $reader.GetItem('File', 'Cmd\Child', 'CurrentUser') }
        Assert-Throws ([Collections.Generic.KeyNotFoundException]) { $reader.GetItem('File', 'Unknown\Child', 'CurrentUser') }
    }

    It 'reads the legacy writer layout with empty value markers' {
        $relative = 'CurrentUser\*\shell\file_utils'
        Set-Value $relative MUIVerb 'File utils'
        $path = "Registry::HKEY_CURRENT_USER\$fixture\$relative"
        $null = New-ItemProperty -LiteralPath $path -Name SubCommands
        $null = New-ItemProperty -LiteralPath $path -Name Extended
        New-Command "$relative\shell\read_content" 'Read content' 'reader "%1"'
        New-Command "$relative\shell\nothing" 'Do nothing' ''
        $group = $reader.GetItem('File', 'file_utils', 'CurrentUser')
        Assert-Equal $group.IsExtended $true
        Assert-Equal $group.ChildCount 1
        Assert-Equal (@($reader.GetChildItems('File', 'file_utils', 'CurrentUser', 1)).Key -join ',') 'read_content'
    }

    It 'exposes every additional value kind, including values the module once reserved' {
        $key = 'CurrentUser\*\shell\A'
        New-Command $key A
        # The former metadata feature stored JSON here; it is now an ordinary value.
        Set-Value $key 'PSWindowsContextMenuManager.Metadata' '{broken'
        Set-Value $key Expand '%TEMP%' ExpandString
        Set-Value $key Many ([string[]] @('a', 'b')) MultiString
        Set-Value $key Bytes ([byte[]] @(1, 2)) Binary
        Set-Value $key Big ([long] 5000000000) QWord
        $values = $reader.GetItem('File', 'A', 'CurrentUser').AdditionalValues
        Assert-Equal $values.Count 5
        Assert-Equal $values['PSWindowsContextMenuManager.Metadata'].Data '{broken'
        Assert-Equal $values['Expand'].Data '%TEMP%'
        Assert-Equal ($values['Many'].Data -join ',') 'a,b'
        Assert-Equal ($values['Bytes'].Data -join ',') '1,2'
        Assert-Equal $values['Big'].Kind.ToString() 'QWord'
    }

    It 'returns null from TryGetItem only for missing or unsupported items' {
        New-Command 'CurrentUser\*\shell\Cmd' Cmd
        Set-Value 'CurrentUser\*\shell\Unsupported' OnlyValue x
        Assert-Equal $reader.TryGetItem('File', 'Cmd', 'CurrentUser').Name Cmd
        Assert-Equal $reader.TryGetItem('File', 'Missing', 'CurrentUser') $null
        Assert-Equal $reader.TryGetItem('File', 'Unsupported', 'CurrentUser') $null
        Assert-Equal $reader.TryGetItem('File', 'Cmd\Child', 'CurrentUser') $null
        Assert-Throws ([ArgumentException]) { $reader.TryGetItem('File', '..', 'CurrentUser') }
    }

    It 'reads uncommitted changes inside a transaction' {
        $transaction = [Wcm.Windows.RegistryTransaction]::new()
        try {
            $store = [Wcm.Windows.RegistryStore]::new('CurrentUser', "$fixture\CurrentUser", $transaction)
            $store.Create('*\shell\Pending', $true)
            $store.Create('*\shell\Pending\command', $true)
            $store.Set('*\shell\Pending', '', 'Pending', 'String')
            $store.Set('*\shell\Pending\command', '', 'pending.exe', 'String')
            $transacted = [Wcm.Windows.ContextMenuReader]::new($roots.Effective, $roots.CurrentUser, $roots.LocalMachine, $transaction)
            Assert-Equal $transacted.GetItem('File', 'Pending', 'CurrentUser').Command 'pending.exe'
            Assert-Equal $reader.TryGetItem('File', 'Pending', 'CurrentUser') $null
        }
        finally { $transaction.Dispose() }
        # Disposing without a commit rolls the change back.
        Assert-Equal $reader.TryGetItem('File', 'Pending', 'CurrentUser') $null
    }

    It 'returns read-only snapshots and never changes the registry' {
        New-Group 'CurrentUser\*\shell\Tools' Tools
        New-Command 'CurrentUser\*\shell\Tools\shell\Leaf' Leaf
        Set-Value 'CurrentUser\*\shell\Tools\shell\Leaf' Extra v
        $before = (Get-Snapshot) -join '|'
        $leaf = $reader.GetItem('File', 'Tools\Leaf', 'CurrentUser')
        $null = $reader.GetChildItems('File', $null, 'CurrentUser', 5)
        Assert-Equal $leaf.AdditionalValues.GetType().Name 'ReadOnlyDictionary`2'
        Assert-Equal $leaf.AdditionalValues['Extra'].Data 'v'
        Assert-Equal ((Get-Snapshot) -join '|') $before
    }
}
