@{
    RootModule           = 'WinForge.psm1'
    ModuleVersion        = '0.4.0'
    GUID                 = '6f3c7f1e-2a7b-4f39-9a51-0f2a3b9d8c41'
    Author               = 'Marko Kosednar'
    CompanyName          = 'Marko Kosednar, System Engineer'
    Copyright            = '(c) 2026 Marko Kosednar. Made by Marko Kosednar - System Engineer.'
    Description          = 'Varno, deklarativno in povratno nastavljanje Windows: aplikacije (winget), tweaki, debloat in popravila. Predogled -> varnostna kopija -> uveljavitev -> razveljavitev.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop')
    FunctionsToExport    = @(
        'Get-WFCatalog', 'Get-WFTweakStatus', 'Get-WFAppStatus', 'Get-WFAppUpdates', 'Get-WFDebloatStatus',
        'Get-WFPlan', 'Invoke-WFApply', 'Get-WFBackup', 'Restore-WFBackup',
        'Export-WFProfile', 'Import-WFProfile', 'Invoke-WFProfile',
        'Get-WFTweakDetail', 'Get-WFWingetInfo', 'Test-WFWingetInstaller', 'Get-WFAppxDetail',
        'Get-WFChocoInfo', 'Install-WFChocolatey', 'Install-WFChocolateyPortable', 'Get-WFChocoMode',
        'Get-WFSystemReport', 'Format-WFSystemReport', 'Get-WFPublicIp',
        'Get-WFString', 'Set-WFLanguage', 'Get-WFLanguage',
        'Show-WinForge', 'Test-WFAdmin', 'Write-WFLog'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            LicenseUri = 'https://github.com/mkosednar/WinForge/blob/main/LICENSE'
            ProjectUri = 'https://github.com/mkosednar/WinForge'
            Tags       = @('Windows', 'winget', 'Chocolatey', 'debloat', 'tweaks', 'WPF', 'sysadmin')
        }
    }
}
