@{
    RootModule = 'PSWindowsContextMenuManager.psm1'
    ModuleVersion = '0.4.0'
    GUID = 'b8a2f9d2-8b5a-4bdf-b50a-99214b63410e'
    Author = 'ElianFabian'
    Description = 'Manage custom Windows Explorer commands and cascading menu groups.'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop','Core')
    TypesToProcess = @('MenuItem.types.ps1xml')
    FunctionsToExport = @(
        'ConvertTo-WcmRegistryPath'
        'Copy-WcmItem'
        'Get-WcmChildItem'
        'Get-WcmItem'
        'Get-WcmItemRegistryValue'
        'Invoke-WcmItem'
        'Move-WcmItem'
        'New-WcmCondition'
        'New-WcmItem'
        'Remove-WcmItem'
        'Remove-WcmItemRegistryValue'
        'Set-WcmItemRegistryValue'
        'Set-WcmItemProperty'
        'Split-WcmKeyPath'
        'Test-WcmCommandItem'
        'Test-WcmGroupItem'
        'Test-WcmKeyPath'
    )
    AliasesToExport = @()
    CmdletsToExport = @()
    VariablesToExport = @()
}
