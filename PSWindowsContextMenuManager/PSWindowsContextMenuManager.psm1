#Requires -Version 5.1
class WcmMenuPathCompleter : System.Management.Automation.IArgumentCompleter {
    [System.Collections.Generic.IEnumerable[System.Management.Automation.CompletionResult]] CompleteArgument(
        [string] $commandName, [string] $parameterName, [string] $wordToComplete,
        [System.Management.Automation.Language.CommandAst] $commandAst, [System.Collections.IDictionary] $boundParameters
    ) {
        # An empty typed collection suppresses PowerShell's filesystem fallback.
        return [System.Management.Automation.CompletionResult[]]@(Get-WcmPathCompletion $commandName $parameterName $wordToComplete $commandAst $boundParameters)
    }
}

if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'PSWindowsContextMenuManager requires Windows.'
}
$script:classes = @{ File = '*'; Directory = 'Directory'; Desktop = 'Directory\Background'; Drive = 'Drive' }
$script:stores = @{
    Effective    = @{ Hive = 'ClassesRoot';   Name = 'HKEY_CLASSES_ROOT';  Anchor = '' }
    CurrentUser  = @{ Hive = 'CurrentUser';   Name = 'HKEY_CURRENT_USER';  Anchor = 'Software\Classes' }
    LocalMachine = @{ Hive = 'LocalMachine';  Name = 'HKEY_LOCAL_MACHINE'; Anchor = 'Software\Classes' }
}
$script:metadataName = 'PSWindowsContextMenuManager.Metadata'
if ($PSVersionTable.PSEdition -eq 'Desktop') {
    Add-Type -AssemblyName System.Runtime.Serialization -ErrorAction Stop
}
if (-not ('Wcm.Windows.RegistryStore' -as [type])) {
    $backendTarget = if ($PSVersionTable.PSEdition -eq 'Desktop') { 'net452' } else { 'netstandard2.0' }
    $backendAssembly = Join-Path $PSScriptRoot "lib/$backendTarget/Wcm.Windows.dll"
    if (Test-Path -LiteralPath $backendAssembly -PathType Leaf) {
        Add-Type -Path $backendAssembly -ErrorAction Stop
    }
    else {
        $backendSource = Join-Path $PSScriptRoot '../Wcm.Windows/RegistryStore.cs'
        if (-not (Test-Path -LiteralPath $backendSource -PathType Leaf)) {
            $backendSource = Join-Path $PSScriptRoot 'Private/RegistryStore.cs'
        }
        if (-not (Test-Path -LiteralPath $backendSource -PathType Leaf)) {
            throw "The Wcm.Windows backend is missing. Build the Windows backend or install a packaged module."
        }
        Add-Type -Path $backendSource -ErrorAction Stop
    }
}
$manifest = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/PSWindowsContextMenuManager.psd1"
$previousPreference = $ErrorActionPreference
try {
    $ErrorActionPreference = 'Stop'
    foreach ($helper in 'Paths','Conditions','Items','RegistryValues','Mutations') {
        . "$PSScriptRoot/Private/$helper.ps1"
    }
    foreach ($name in $manifest.FunctionsToExport) {
        $file = Join-Path $PSScriptRoot "Public/$name.ps1"
        . $file
        $loaded = Get-Command -Name $name -CommandType Function
        if ($loaded.ScriptBlock.File -ne [IO.Path]::GetFullPath($file)) { throw "Missing public function in '$file'." }
    }
    . "$PSScriptRoot/ArgumentCompleter.ps1"
}
finally {
    $ErrorActionPreference = $previousPreference
}
Export-ModuleMember -Function $manifest.FunctionsToExport
