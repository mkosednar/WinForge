Set-StrictMode -Version 2.0

foreach ($folder in 'Private', 'Public', 'Gui') {
    $dir = Join-Path $PSScriptRoot $folder
    if (Test-Path $dir) {
        foreach ($file in Get-ChildItem -Path $dir -Filter '*.ps1' | Sort-Object Name) { . $file.FullName }
    }
}

# Privzeti jezik: shranjena nastavitev ali jezik sistema.
$script:Lang = (Get-WFSettings).lang

$exports = @(
    'Get-WFCatalog', 'Get-WFTweakStatus', 'Get-WFAppStatus', 'Get-WFAppUpdates', 'Get-WFDebloatStatus',
    'Get-WFPlan', 'Invoke-WFApply', 'Get-WFBackup', 'Restore-WFBackup',
    'Export-WFProfile', 'Import-WFProfile', 'Invoke-WFProfile',
    'Get-WFTweakDetail', 'Get-WFWingetInfo', 'Test-WFWingetInstaller', 'Get-WFAppxDetail',
    'Get-WFChocoInfo', 'Install-WFChocolatey', 'Install-WFChocolateyPortable', 'Get-WFChocoMode',
        'Get-WFSystemReport', 'Format-WFSystemReport', 'Get-WFPublicIp',
    'Get-WFString', 'Set-WFLanguage', 'Get-WFLanguage',
    'Show-WinForge', 'Test-WFAdmin', 'Write-WFLog'
)
Export-ModuleMember -Function $exports
