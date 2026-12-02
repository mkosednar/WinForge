<#
.SYNOPSIS
WinForge - run or install.

Downloads the official WinForge release ZIP from GitHub and verifies its SHA256 (and the Authenticode
signature when the release is signed). Messages follow the Windows language (Slovenian or English).

Default - run without installing (nothing stays on the PC, no shortcuts):
    irm https://kosednar.eu/winforge | iex
  WinForge is extracted to a temporary folder that only administrators can modify, started with
  administrator rights and deleted again when it is closed. Undo backups and logs stay in
  %ProgramData%\WinForge, so changes can still be undone later.

Install permanently (own PC), optionally with Desktop and Start-menu shortcuts:
    & ([scriptblock]::Create((irm https://kosednar.eu/winforge))) -Install
    & ([scriptblock]::Create((irm https://kosednar.eu/winforge))) -Install -Shortcut

Review first:
    irm https://kosednar.eu/winforge -OutFile "$env:TEMP\winforge-install.ps1"
    notepad "$env:TEMP\winforge-install.ps1"
    powershell -ExecutionPolicy Bypass -File "$env:TEMP\winforge-install.ps1"

Made by Marko Kosednar - System Engineer
#>
[CmdletBinding()]
param(
    [switch]$Install,                      # keep WinForge in -Destination instead of running it from a temporary folder
    [switch]$Shortcut,                     # with -Install: Desktop and Start-menu shortcuts
    [string]$Destination = (Join-Path $env:LOCALAPPDATA 'WinForge'),
    [switch]$NoLaunch,                     # with -Install: do not start WinForge afterwards
    [string]$Repo = 'mkosednar/WinForge',
    [string]$BaseUrl,                      # for testing/mirrors: folder URL with WinForge.zip + WinForge.zip.sha256
    [ValidateSet('auto', 'sl', 'en')][string]$Language = 'auto'
)
# Everything runs in its own scope: with "irm ... | iex" the script runs inside the caller's session,
# so preferences, helper functions and variables must not leak into it.
# This file must stay pure ASCII: "irm" decodes it without a charset, so Slovenian letters are built
# from character codes below.
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

    $lang = $Language
    if ($lang -eq 'auto') {
        $ui = [Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName
        $fmt = [Globalization.CultureInfo]::CurrentCulture.TwoLetterISOLanguageName
        $lang = if ($ui -eq 'sl' -or $fmt -eq 'sl') { 'sl' } else { 'en' }
    }
    $cv = [char]0x010D; $sv = [char]0x0161; $zv = [char]0x017E   # c, s, z with caron
    $text = @{
        sl = @{
            title     = 'Varno nastavljanje Windows'
            signature = "Izdelal Marko Kosednar - Sistemski in${zv}enir"
            core      = 'WinForge potrebuje Windows PowerShell 5.1; zagnan bo s powershell.exe.'
            download  = "Prena${sv}am zadnjo izdajo"
            source    = 'Vir: {0}'
            shaOk     = 'SHA256 preverjen: {0}'
            shaBad    = "SHA256 se ne ujema (pri${cv}akovano {0}, dobljeno {1}). Prekinjeno."
            layout    = "Nepri${cv}akovana vsebina arhiva (manjka Start-WinForge.ps1). Prekinjeno."
            signed    = 'Podpisal: {0}'
            sigBad    = 'Neveljaven podpis na Start-WinForge.ps1 ({0}). Prekinjeno.'
            notSigned = 'Izdaja ni digitalno podpisana (SHA256 je preverjen).'
            run       = 'Zaganjam WinForge {0} brez namestitve'
            runNote   = "Po zaprtju WinForge se za${cv}asne datoteke samodejno pobri${sv}ejo."
            uac       = "Potrdite skrbni${sv}ke pravice v oknu Nadzor uporabni${sv}kih ra${cv}unov."
            noAdmin   = "Skrbni${sv}ke pravice niso bile odobrene - WinForge te${cv}e v na${cv}inu predogleda."
            closed    = "WinForge je zaprt, za${cv}asne datoteke so pobrisane."
            runFail   = "WinForge se je kon${cv}al z napako (koda {0}). Podrobnosti so v dnevniku %ProgramData%\WinForge\logs."
            install   = "Name${sv}${cv}am WinForge {0} v {1}"
            update    = 'Posodabljam WinForge {0} -> {1} v {2}'
            inUse     = 'Stare razli' + $cv + 'ice ni mogo' + $cv + 'e zamenjati - zaprite WinForge in poskusite znova.'
            shortcuts = "Ustvarjam bli${zv}njici (namizje, meni Start)"
            start     = 'Zaganjam WinForge'
            done      = "WinForge {0} je name${sv}${cv}en."
            laterLnk  = "Za${zv}enete ga z bli${zv}njico na namizju ali v meniju Start."
            laterCmd  = "Za${zv}enete ga z: {0}"
            failed    = 'Ni uspelo: {0}'
        }
        en = @{
            title     = 'Safe Windows setup'
            signature = 'Made by Marko Kosednar - System Engineer'
            core      = 'WinForge needs Windows PowerShell 5.1; it will be started with powershell.exe.'
            download  = 'Downloading the latest release'
            source    = 'Source: {0}'
            shaOk     = 'SHA256 verified: {0}'
            shaBad    = 'SHA256 mismatch (expected {0}, got {1}). Aborted.'
            layout    = 'Unexpected archive layout (Start-WinForge.ps1 missing). Aborted.'
            signed    = 'Signed by: {0}'
            sigBad    = 'Invalid signature on Start-WinForge.ps1 ({0}). Aborted.'
            notSigned = 'Release is not code-signed (SHA256 verified).'
            run       = 'Starting WinForge {0} without installing'
            runNote   = 'When you close WinForge, the temporary files are removed automatically.'
            uac       = 'Confirm administrator rights in the User Account Control prompt.'
            noAdmin   = 'Administrator rights were not granted - WinForge runs in preview-only mode.'
            closed    = 'WinForge closed, temporary files removed.'
            runFail   = 'WinForge ended with an error (exit code {0}). Details are in the log under %ProgramData%\WinForge\logs.'
            install   = 'Installing WinForge {0} to {1}'
            update    = 'Updating WinForge {0} -> {1} in {2}'
            inUse     = 'The previous version cannot be replaced - close WinForge and try again.'
            shortcuts = 'Creating shortcuts (Desktop, Start menu)'
            start     = 'Starting WinForge'
            done      = 'WinForge {0} is installed.'
            laterLnk  = 'Start it from the Desktop or Start-menu shortcut.'
            laterCmd  = 'Start it with: {0}'
            failed    = 'Failed: {0}'
        }
    }[$lang]
    function T([string]$Key) { [string]::Format($text[$Key], [object[]]$args) }
    function Write-Step([string]$Text) { Write-Host ('[{0:HH:mm:ss}] ==> {1}' -f (Get-Date), $Text) -ForegroundColor Cyan }
    function Write-Info([string]$Text, [string]$Color = 'Gray') { Write-Host ('               {0}' -f $Text) -ForegroundColor $Color }
    function Get-Version([string]$Root) {
        try { [string](Import-PowerShellDataFile (Join-Path $Root 'src\WinForge\WinForge.psd1')).ModuleVersion } catch { '' }
    }

    # Banner (own ASCII art) shown while WinForge is downloaded and started.
    $banner = @'
  __        __ _         _____
  \ \      / /(_) _ __  |  ___|  ___   _ __   __ _   ___
   \ \ /\ / / | || '_ \ | |_    / _ \ | '__| / _` | / _ \
    \ V  V /  | || | | ||  _|  | (_) || |   | (_| ||  __/
     \_/\_/   |_||_| |_||_|     \___/ |_|    \__, | \___|
                                             |___/
'@
    Write-Host ''
    foreach ($line in ($banner -split "`r?`n")) { Write-Host $line -ForegroundColor Green }
    Write-Host ''
    Write-Host ('  ====== {0} ======' -f (T 'title')) -ForegroundColor DarkGreen
    Write-Host ('  ====== {0} ======' -f (T 'signature')) -ForegroundColor DarkGreen
    Write-Host ''
    Write-Host ('[{0:yyyy-MM-dd HH:mm:ss}] [INFO] PowerShell {1} ({2}), Windows {3}' -f (Get-Date), $PSVersionTable.PSVersion, $PSVersionTable.PSEdition, [Environment]::OSVersion.Version) -ForegroundColor DarkGray
    if ($PSVersionTable.PSEdition -eq 'Core' -or [Environment]::OSVersion.Platform -ne 'Win32NT') { Write-Info (T 'core') 'Yellow' }

    $base = if ($BaseUrl) { $BaseUrl.TrimEnd('/') } else { "https://github.com/$Repo/releases/latest/download" }
    $tmp = Join-Path $env:TEMP ('winforge-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        Write-Step (T 'download')
        Write-Info (T 'source' $base)
        $zip = Join-Path $tmp 'WinForge.zip'
        Invoke-WebRequest -Uri "$base/WinForge.zip" -OutFile $zip -UseBasicParsing
        # GitHub serves release assets as application/octet-stream, so save and read the .sha256 as text.
        $shaFile = Join-Path $tmp 'WinForge.zip.sha256'
        Invoke-WebRequest -Uri "$base/WinForge.zip.sha256" -OutFile $shaFile -UseBasicParsing
        $expected = (([IO.File]::ReadAllText($shaFile)).Trim() -split '\s+')[0].ToUpperInvariant()
        $actual = (Get-FileHash $zip -Algorithm SHA256).Hash.ToUpperInvariant()
        if ($expected -notmatch '^[0-9A-F]{64}$' -or $actual -ne $expected) { throw (T 'shaBad' $expected $actual) }
        Write-Info (T 'shaOk' $actual) 'Green'

        # Check the archive layout and signature in a scratch copy (the run mode extracts again, see below).
        $x = Join-Path $tmp 'x'
        Expand-Archive -Path $zip -DestinationPath $x
        $launcher = Join-Path $x 'Start-WinForge.ps1'
        if (-not (Test-Path $launcher)) { throw (T 'layout') }
        $sig = Get-AuthenticodeSignature $launcher
        if ($sig.Status -eq 'Valid') { Write-Info (T 'signed' $sig.SignerCertificate.Subject) 'Green' }
        elseif ($sig.Status -ne 'NotSigned') { throw (T 'sigBad' $sig.Status) }
        else { Write-Info (T 'notSigned') 'Yellow' }
        $newVer = Get-Version $x

        if (-not $Install) {
            # --- Run without installing -------------------------------------------------------------
            # A separate (elevated) PowerShell re-reads the ZIP into memory, checks the SHA256 of exactly
            # those bytes, extracts them into a new folder under %SystemRoot%\Temp that only SYSTEM and
            # Administrators may modify, runs WinForge and deletes the folder when WinForge is closed.
            # The child script is passed inline (-EncodedCommand), so nothing a standard user can change
            # is executed with administrator rights.
            Write-Step (T 'run' $newVer)
            Write-Info (T 'runNote')
            $child = @'
$ErrorActionPreference = 'Stop'
$zip = '__ZIP__'; $hash = '__HASH__'; $elevated = __ELEVATED__
$bytes = [IO.File]::ReadAllBytes($zip)
$sha = [Security.Cryptography.SHA256]::Create()
$h = -join ($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString('X2') })
if ($h -ne $hash) { exit 3 }
$root = if ($elevated) { Join-Path $env:SystemRoot 'Temp' } else { $env:TEMP }
$dir = Join-Path $root ('WinForge-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $dir | Out-Null
try {
    if ($elevated) {
        $acl = New-Object Security.AccessControl.DirectorySecurity
        $acl.SetAccessRuleProtection($true, $false)
        $inh = [Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
        foreach ($sid in 'S-1-5-18', 'S-1-5-32-544') {
            $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier $sid), 'FullControl', $inh, 'None', 'Allow')))
        }
        Set-Acl -LiteralPath $dir -AclObject $acl   # only SYSTEM and Administrators, nothing inherited from Temp
    }
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $archive = New-Object IO.Compression.ZipArchive((New-Object IO.MemoryStream(,$bytes)))
    $full = [IO.Path]::GetFullPath($dir).TrimEnd('\') + '\'
    foreach ($e in $archive.Entries) {
        $target = [IO.Path]::GetFullPath((Join-Path $dir $e.FullName))
        if (-not $target.StartsWith($full, [StringComparison]::OrdinalIgnoreCase)) { exit 4 }
        if ($e.FullName.EndsWith('/')) { New-Item -ItemType Directory -Path $target -Force | Out-Null; continue }
        New-Item -ItemType Directory -Path (Split-Path $target) -Force | Out-Null
        [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $target, $true)
    }
    $archive.Dispose()
    # WinForge runs in its own process; this one waits and then removes the folder (no open file handles left).
    $wfArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', ('"{0}"' -f (Join-Path $dir 'Start-WinForge.ps1')))
    if (-not $elevated) { $wfArgs += '-NoElevate' }
    $wf = Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList $wfArgs -WorkingDirectory $env:SystemRoot -WindowStyle Hidden -Wait -PassThru
    $code = $wf.ExitCode
} finally {
    Set-Location $env:SystemRoot
    Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
}
exit $code
'@
            $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
            $ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
            $makeArgs = {
                param([bool]$Elevated)
                $code = $child.Replace('__ZIP__', $zip.Replace("'", "''")).Replace('__HASH__', $actual).Replace('__ELEVATED__', $(if ($Elevated) { '$true' } else { '$false' }))
                @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-EncodedCommand', [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code)))
            }
            $proc = $null
            if ($isAdmin) {
                $proc = Start-Process -FilePath $ps -ArgumentList (& $makeArgs $true) -WindowStyle Hidden -Wait -PassThru
            } else {
                Write-Info (T 'uac') 'Yellow'
                try { $proc = Start-Process -FilePath $ps -ArgumentList (& $makeArgs $true) -Verb RunAs -WindowStyle Hidden -Wait -PassThru }
                catch {
                    Write-Info (T 'noAdmin') 'Yellow'
                    $proc = Start-Process -FilePath $ps -ArgumentList (& $makeArgs $false) -WindowStyle Hidden -Wait -PassThru
                }
            }
            if ($proc -and $proc.ExitCode -ne 0) { throw (T 'runFail' $proc.ExitCode) }
            Write-Host ''
            Write-Host (T 'closed') -ForegroundColor Green
            Write-Host ''
            return
        }

        # --- Install permanently ---------------------------------------------------------------------
        $app = Join-Path $Destination 'app'
        $oldVer = if (Test-Path $app) { Get-Version $app } else { '' }
        if ($oldVer) { Write-Step (T 'update' $oldVer $newVer $Destination) } else { Write-Step (T 'install' $newVer $Destination) }
        # Move the previous version aside first: if WinForge is running, the rename fails and nothing is
        # touched, instead of a half-deleted installation.
        $old = $null
        if (Test-Path $app) {
            $old = '{0}.old-{1}' -f $app, [guid]::NewGuid().ToString('N').Substring(0, 8)
            try { Rename-Item -LiteralPath $app -NewName (Split-Path $old -Leaf) } catch { throw (T 'inUse') }
        }
        New-Item -ItemType Directory -Path $app -Force | Out-Null
        Copy-Item (Join-Path $x '*') $app -Recurse -Force
        Get-ChildItem $app -Recurse -File | Unblock-File
        if ($old) { Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue }

        if ($Shortcut) {
            Write-Step (T 'shortcuts')
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $app 'Start-WinForge.ps1') -CreateShortcut | Out-Null
        }
        if (-not $NoLaunch) {
            Write-Step (T 'start')
            Start-Process powershell.exe -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"{0}"' -f (Join-Path $app 'Start-WinForge.ps1')))
        }
        Write-Host ''
        Write-Host (T 'done' $newVer) -ForegroundColor Green
        if ($Shortcut) { Write-Host (T 'laterLnk') -ForegroundColor Gray } else { Write-Host (T 'laterCmd' (Join-Path $app 'Start-WinForge.cmd')) -ForegroundColor Gray }
        Write-Host ''
    } catch {
        Write-Host ''
        Write-Host (T 'failed' $_.Exception.Message) -ForegroundColor Red
        Write-Host ''
    } finally {
        Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}
