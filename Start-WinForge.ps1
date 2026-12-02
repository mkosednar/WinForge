#Requires -Version 5.1
<#
.SYNOPSIS
Zažene WinForge (GUI) ali brez GUI-ja uveljavi profil.

.EXAMPLE
.\Start-WinForge.ps1
Odpre grafični vmesnik (po potrebi zaprosi za skrbniške pravice).

.EXAMPLE
.\Start-WinForge.ps1 -ProfilePath .\profiles\priporoceno.json -WhatIf
Pokaže, kaj bi profil spremenil, brez sprememb.

.EXAMPLE
.\Start-WinForge.ps1 -CreateShortcut
Ustvari bližnjico z ikono WinForge na namizju in v meniju Start (za trenutnega uporabnika).
#>
[CmdletBinding()]
param(
    [string]$ProfilePath,
    [switch]$WhatIf,
    [switch]$NoRestorePoint,
    [switch]$NoElevate,
    [switch]$CreateShortcut
)
$ErrorActionPreference = 'Stop'

if ($CreateShortcut) {
    # Bližnjica zažene WinForge brez konzolnega okna, z lastno ikono.
    $shell = New-Object -ComObject WScript.Shell
    $ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $icon = Join-Path $PSScriptRoot 'src\WinForge\Gui\winforge.ico'
    foreach ($dir in @([Environment]::GetFolderPath('Desktop'), (Join-Path ([Environment]::GetFolderPath('StartMenu')) 'Programs'))) {
        $lnk = $shell.CreateShortcut((Join-Path $dir 'WinForge.lnk'))
        $lnk.TargetPath = $ps
        $lnk.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
        $lnk.WorkingDirectory = $PSScriptRoot
        $lnk.IconLocation = "$icon,0"
        $lnk.Description = 'WinForge - Made by Marko Kosednar'
        $lnk.Save()
        $label = if ([Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'sl') { 'Bližnjica' } else { 'Shortcut' }
        Write-Host "${label}: $(Join-Path $dir 'WinForge.lnk')" -ForegroundColor Green
    }
    return
}

$isAdmin   = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$isDesktop = $PSVersionTable.PSEdition -eq 'Desktop'
$isSta     = [Threading.Thread]::CurrentThread.ApartmentState -eq 'STA'
$needsAdmin = -not $isAdmin -and -not $NoElevate -and -not $WhatIf

if ($needsAdmin -or -not $isDesktop -or -not $isSta) {
    # Ponovni zagon v Windows PowerShell 5.1 (STA, po potrebi kot skrbnik).
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-File', "`"$PSCommandPath`"")
    if ($ProfilePath)    { $argList += @('-ProfilePath', "`"$((Resolve-Path $ProfilePath).Path)`"") }
    if ($WhatIf)         { $argList += '-WhatIf' }
    if ($NoRestorePoint) { $argList += '-NoRestorePoint' }
    if ($NoElevate)      { $argList += '-NoElevate' }
    if (-not $ProfilePath) { $argList = @('-WindowStyle', 'Hidden') + $argList } else { $argList = @('-NoExit') + $argList }
    $start = @{ FilePath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"; ArgumentList = $argList }
    if ($needsAdmin) { $start.Verb = 'RunAs' }
    # Okno skrije že Windows ob zagonu (sicer bi se konzola za trenutek ali trajno pokazala).
    if (-not $ProfilePath) { $start.WindowStyle = 'Hidden' }
    Start-Process @start
    return
}

Import-Module (Join-Path $PSScriptRoot 'src\WinForge\WinForge.psd1') -Force

if ($ProfilePath) {
    Invoke-WFProfile -Path $ProfilePath -NoRestorePoint:$NoRestorePoint -WhatIf:$WhatIf
} else {
    Show-WinForge
}
