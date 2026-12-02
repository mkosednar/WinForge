<#
.SYNOPSIS
WinForge installer / updater.

Downloads the official WinForge release ZIP from GitHub, verifies its SHA256 (and the Authenticode
signature when the release is signed), extracts it to %LOCALAPPDATA%\WinForge, creates Desktop and
Start-menu shortcuts and starts WinForge. Nothing is executed from the web directly: WinForge itself
runs from the verified local files.

Quick install (Windows PowerShell):
    irm https://kosednar.eu/winforge | iex

Review first:
    irm https://kosednar.eu/winforge -OutFile "$env:TEMP\winforge-install.ps1"
    notepad "$env:TEMP\winforge-install.ps1"
    powershell -ExecutionPolicy Bypass -File "$env:TEMP\winforge-install.ps1"

Made by Marko Kosednar - System Engineer
#>
[CmdletBinding()]
param(
    [string]$Repo = 'mkosednar/WinForge',
    [string]$BaseUrl,                      # for testing/mirrors: folder URL with WinForge.zip + WinForge.zip.sha256
    [string]$Destination = (Join-Path $env:LOCALAPPDATA 'WinForge'),
    [switch]$NoShortcut,
    [switch]$NoLaunch
)
# Everything runs in its own scope: with "irm ... | iex" the script runs inside the caller's session,
# so preferences, helper functions and variables must not leak into it.
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

    function Write-Step([string]$Text) { Write-Host "==> $Text" -ForegroundColor Cyan }

    if ($PSVersionTable.PSEdition -eq 'Core' -or [Environment]::OSVersion.Platform -ne 'Win32NT') {
        Write-Host 'WinForge needs Windows PowerShell 5.1 on Windows; it will be started with powershell.exe.' -ForegroundColor Yellow
    }

    $base = if ($BaseUrl) { $BaseUrl.TrimEnd('/') } else { "https://github.com/$Repo/releases/latest/download" }
    $tmp = Join-Path $env:TEMP ('winforge-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        Write-Step "Downloading WinForge from $base"
        $zip = Join-Path $tmp 'WinForge.zip'
        Invoke-WebRequest -Uri "$base/WinForge.zip" -OutFile $zip -UseBasicParsing
        # GitHub serves release assets as application/octet-stream, so save and read the .sha256 as text.
        $shaFile = Join-Path $tmp 'WinForge.zip.sha256'
        Invoke-WebRequest -Uri "$base/WinForge.zip.sha256" -OutFile $shaFile -UseBasicParsing
        $expected = (([IO.File]::ReadAllText($shaFile)).Trim() -split '\s+')[0].ToUpperInvariant()
        $actual = (Get-FileHash $zip -Algorithm SHA256).Hash.ToUpperInvariant()
        if ($expected -notmatch '^[0-9A-F]{64}$' -or $actual -ne $expected) { throw "SHA256 mismatch (expected $expected, got $actual). Installation aborted." }
        Write-Host "    SHA256 OK: $actual" -ForegroundColor Green

        Write-Step 'Extracting'
        $x = Join-Path $tmp 'x'
        Expand-Archive -Path $zip -DestinationPath $x
        $launcher = Join-Path $x 'Start-WinForge.ps1'
        if (-not (Test-Path $launcher)) { throw 'Unexpected archive layout (Start-WinForge.ps1 missing).' }

        # If the release is signed, the signature must be valid.
        $sig = Get-AuthenticodeSignature $launcher
        if ($sig.Status -eq 'Valid') { Write-Host "    Signed by: $($sig.SignerCertificate.Subject)" -ForegroundColor Green }
        elseif ($sig.Status -ne 'NotSigned') { throw "Invalid signature on Start-WinForge.ps1 ($($sig.Status)). Installation aborted." }
        else { Write-Host '    Release is not code-signed (SHA256 verified).' -ForegroundColor Yellow }

        Write-Step "Installing to $Destination"
        $app = Join-Path $Destination 'app'
        if (Test-Path $app) { Remove-Item $app -Recurse -Force }
        New-Item -ItemType Directory -Path $app -Force | Out-Null
        Copy-Item (Join-Path $x '*') $app -Recurse -Force
        Get-ChildItem $app -Recurse -File | Unblock-File

        if (-not $NoShortcut) {
            Write-Step 'Creating shortcuts'
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $app 'Start-WinForge.ps1') -CreateShortcut
        }
        if (-not $NoLaunch) {
            Write-Step 'Starting WinForge'
            Start-Process powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"{0}"' -f (Join-Path $app 'Start-WinForge.ps1')))
        }
        Write-Host 'Done.' -ForegroundColor Green
    } catch {
        Write-Host "WinForge installation failed: $($_.Exception.Message)" -ForegroundColor Red
    } finally {
        Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}
