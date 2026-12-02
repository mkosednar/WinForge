# Operacije, ki niso preprosta "stanja": winget, Appx, popravila.

$script:WingetCommon = @('--exact', '--silent', '--accept-package-agreements', '--accept-source-agreements', '--source', 'winget')

# Chocolatey: 1641/3010 = uspešno, potreben ponovni zagon.
$script:ChocoOkCodes = @(0, 1641, 3010)

function Invoke-WFChoco {
    <#
    Zažene choco.exe. Za prenosni Chocolatey nastavi ChocolateyInstall samo za ta proces in samo za čas klica,
    zato sistemske spremenljivke in PATH ostanejo nespremenjeni.
    #>
    param([string[]]$ArgumentList, [int[]]$OkExitCodes = $script:ChocoOkCodes, [switch]$Quiet, [switch]$PassThru)
    $root = Get-WFChocoRoot
    if (-not $root) { throw (tr 'err.noChoco') }
    $prev = $env:ChocolateyInstall
    $env:ChocolateyInstall = $root
    try {
        Invoke-WFNative -FilePath (Join-Path $root 'choco.exe') -ArgumentList $ArgumentList -OkExitCodes $OkExitCodes -Quiet:$Quiet -PassThru:$PassThru
    } finally {
        $env:ChocolateyInstall = $prev
    }
}

function Install-WFApp {
    param([Parameter(Mandatory)][string]$Id, [ValidateSet('winget', 'choco')][string]$Manager = 'winget')
    if ($Manager -eq 'choco') {
        $null = Invoke-WFChoco -ArgumentList @('install', $Id, '-y', '--no-progress')
        return
    }
    # -1978335189 = APPINSTALLER_CLI_ERROR_UPDATE_NOT_APPLICABLE (že nameščeno, ni novejše)
    $null = Invoke-WFNative -FilePath 'winget.exe' -ArgumentList (@('install', '--id', $Id) + $script:WingetCommon) -OkExitCodes @(0, -1978335189)
}

function Update-WFApp {
    <# Posodobi nameščeno aplikacijo na najnovejšo različico. #>
    param([Parameter(Mandatory)][string]$Id, [ValidateSet('winget', 'choco')][string]$Manager = 'winget')
    if ($Manager -eq 'choco') {
        $null = Invoke-WFChoco -ArgumentList @('upgrade', $Id, '-y', '--no-progress')
        return
    }
    # -1978335189 = ni novejše različice (medtem že posodobljeno)
    $null = Invoke-WFNative -FilePath 'winget.exe' -ArgumentList (@('upgrade', '--id', $Id) + $script:WingetCommon) -OkExitCodes @(0, -1978335189)
}

function Uninstall-WFApp {
    param([Parameter(Mandatory)][string]$Id, [ValidateSet('winget', 'choco')][string]$Manager = 'winget')
    if ($Manager -eq 'choco') {
        $null = Invoke-WFChoco -ArgumentList @('uninstall', $Id, '-y', '--no-progress')
        return
    }
    $null = Invoke-WFNative -FilePath 'winget.exe' -ArgumentList @('uninstall', '--id', $Id, '--exact', '--silent', '--accept-source-agreements')
}

function Install-WFChocolatey {
    <#
    .SYNOPSIS
    Namesti Chocolatey prek uradnega winget paketa (Chocolatey.Chocolatey) - brez "irm | iex".
    Namestitev se zabeleži v Zgodovino, zato jo lahko razveljaviš.
    #>
    [CmdletBinding()]
    param()
    Assert-WFAdmin
    Protect-WFDataRoot
    if ((Get-WFChocoMode) -eq 'system') { return }
    Write-WFLog (tr 'log.installing' 'Chocolatey') Step
    Install-WFApp -Id 'Chocolatey.Chocolatey' -Manager winget
    if (-not (Get-WFChocoRoot)) { throw (tr 'err.noChoco') }
    $backup = [pscustomobject]@{
        id = (Get-Date -Format 'yyyyMMdd-HHmmss'); created = (Get-Date).ToString('s'); computer = $env:COMPUTERNAME
        user = $env:USERNAME; build = Get-WFOSBuild; restored = $null
        entries = @([pscustomobject]@{ kind = 'app'; id = 'Chocolatey.Chocolatey'; name = 'Chocolatey'; manager = 'winget' })
    }
    Save-WFBackup $backup
    Write-WFLog (tr 'log.installed' 'Chocolatey') Ok
}

function Install-WFChocolateyPortable {
    <#
    .SYNOPSIS
    Prenosni Chocolatey samo za WinForge: uradni paket "chocolatey" s community.chocolatey.org,
    preverjen SHA512 (iz API-ja) in Authenticode podpis choco.exe (Chocolatey Software), razširjen v
    %ProgramData%\WinForge\choco. PATH in sistemske spremenljivke se ne spremenijo.
    Zabeleži se v Zgodovino; razveljavitev izbriše mapo.
    #>
    [CmdletBinding()]
    param()
    Assert-WFAdmin
    Protect-WFDataRoot
    $root = Get-WFPortableChocoRoot
    $info = Get-WFChocoInfo -Id 'chocolatey'
    if (-not $info.Found -or -not $info.Hash) { throw (tr 'dk.chocoNotFound') }
    Write-WFLog (tr 'log.chocoDownloading' $info.Version) Step

    $tmp = Join-Path $env:TEMP ('winforge-choco-{0}' -f [guid]::NewGuid())
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    try {
        try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
        $pkg = Join-Path $tmp 'chocolatey.zip'
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri ('https://community.chocolatey.org/api/v2/package/chocolatey/{0}' -f $info.Version) -OutFile $pkg -UseBasicParsing -TimeoutSec 120

        # SHA512 paketa mora ustrezati uradni vrednosti iz API-ja (base64).
        $hex = (Get-FileHash $pkg -Algorithm SHA512).Hash
        $bytes = New-Object byte[] ($hex.Length / 2)
        for ($i = 0; $i -lt $bytes.Length; $i++) { $bytes[$i] = [Convert]::ToByte($hex.Substring($i * 2, 2), 16) }
        if ([Convert]::ToBase64String($bytes) -ne $info.Hash) { throw (tr 'err.chocoHash' $info.Version) }

        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $x = Join-Path $tmp 'x'
        [IO.Compression.ZipFile]::ExtractToDirectory($pkg, $x)
        $src = Join-Path $x 'tools\chocolateyInstall'
        $exe = Join-Path $src 'choco.exe'
        if (-not (Test-Path $exe)) { throw (tr 'err.chocoLayout') }

        # choco.exe mora imeti veljaven podpis Chocolatey Software.
        $sig = Get-AuthenticodeSignature -FilePath $exe
        $subject = if ($sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { '' }
        if ($sig.Status -ne 'Valid' -or $subject -notmatch 'O="?Chocolatey Software') { throw (tr 'err.chocoSig' ('{0} {1}' -f $sig.Status, $subject)) }
        Write-WFLog (tr 'log.chocoVerified' $subject) Ok

        if (Test-Path $root) { Remove-Item -LiteralPath $root -Recurse -Force }
        New-Item -ItemType Directory -Path $root -Force | Out-Null
        Copy-Item -Path (Join-Path $src '*') -Destination $root -Recurse -Force
        # choco.exe teče s skrbniškimi pravicami - brez zaklenjene mape ga ne pustimo na disku.
        try { Protect-WFFolder $root }
        catch { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue; throw }
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }

    $ver = (@(Invoke-WFChoco -ArgumentList @('--version') -Quiet -PassThru) | Where-Object { $_ -match '^\d' } | Select-Object -First 1)
    $backup = [pscustomobject]@{
        id = (Get-Date -Format 'yyyyMMdd-HHmmss'); created = (Get-Date).ToString('s'); computer = $env:COMPUTERNAME
        user = $env:USERNAME; build = Get-WFOSBuild; restored = $null
        entries = @([pscustomobject]@{ kind = 'folder'; id = $root; name = 'Chocolatey (WinForge)' })
    }
    Save-WFBackup $backup
    Write-WFLog (tr 'log.portableReady' $ver $root) Ok
}

function Remove-WFAppx {
    param([Parameter(Mandatory)][string]$Name)
    $removed = $false
    foreach ($p in @(Get-AppxPackage -AllUsers -Name $Name -ErrorAction SilentlyContinue)) {
        Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop
        $removed = $true
    }
    foreach ($p in @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object DisplayName -eq $Name)) {
        $null = Remove-AppxProvisionedPackage -Online -PackageName $p.PackageName -ErrorAction Stop
        $removed = $true
    }
    $removed
}

$script:RepairScripts = @{
    'repair.sfc' = {
        Invoke-WFNative -FilePath "$env:SystemRoot\System32\sfc.exe" -ArgumentList @('/scannow') -Encoding ([Text.Encoding]::Unicode) -OkExitCodes @(0, 1) | Out-Null
    }
    'repair.dism' = {
        Invoke-WFNative -FilePath "$env:SystemRoot\System32\dism.exe" -ArgumentList @('/Online', '/Cleanup-Image', '/RestoreHealth') | Out-Null
    }
    'repair.component-cleanup' = {
        Invoke-WFNative -FilePath "$env:SystemRoot\System32\dism.exe" -ArgumentList @('/Online', '/Cleanup-Image', '/StartComponentCleanup') | Out-Null
    }
    'repair.temp-cleanup' = {
        $before = 0; $failed = 0
        foreach ($dir in @($env:TEMP, "$env:SystemRoot\Temp")) {
            if (-not (Test-Path $dir)) { continue }
            foreach ($item in Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue) {
                $before++
                try { Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop } catch { $failed++ }
            }
        }
        Write-WFLog (tr 'log.tempCleanup' ($before - $failed) $failed)
    }
    'repair.reset-wu' = {
        $services = 'wuauserv', 'bits', 'cryptsvc', 'msiserver'
        foreach ($s in $services) { Stop-Service -Name $s -Force -ErrorAction SilentlyContinue }
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        foreach ($p in @("$env:SystemRoot\SoftwareDistribution", "$env:SystemRoot\System32\catroot2")) {
            if (Test-Path $p) {
                Rename-Item -LiteralPath $p -NewName ("{0}.bak-{1}" -f (Split-Path $p -Leaf), $stamp) -ErrorAction Stop
                Write-WFLog (tr 'log.renamed' $p $stamp)
            }
        }
        foreach ($s in $services) { Start-Service -Name $s -ErrorAction SilentlyContinue }
    }
    'repair.wu-detect' = {
        # Windows 10/11: UsoClient; wuauclt /detectnow je na novejših sistemih brez učinka, a neškodljiv (starejši/WSUS odjemalci).
        $wsus = Get-WFRegValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'WUServer'
        if ($wsus) { Write-WFLog (tr 'log.wsus.server' $wsus) } else { Write-WFLog (tr 'log.wsus.none') }
        Start-Service -Name wuauserv -ErrorAction SilentlyContinue
        $uso = "$env:SystemRoot\System32\UsoClient.exe"
        if (Test-Path $uso) { Invoke-WFNative -FilePath $uso -ArgumentList @('StartScan') -OkExitCodes @(0, 1) -Quiet | Out-Null }
        $wua = "$env:SystemRoot\System32\wuauclt.exe"
        if (Test-Path $wua) { Invoke-WFNative -FilePath $wua -ArgumentList @('/detectnow', '/reportnow') -OkExitCodes @(0, 1) -Quiet | Out-Null }
        Write-WFLog (tr 'log.wu.scan') Ok
    }
    'repair.wsus-reset' = {
        $key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate'
        $wsus = Get-WFRegValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'WUServer'
        if ($wsus) { Write-WFLog (tr 'log.wsus.server' $wsus) } else { Write-WFLog (tr 'log.wsus.none') Warn }
        $old = Get-WFRegValue $key 'SusClientId'
        Stop-Service -Name wuauserv, bits -Force -ErrorAction SilentlyContinue
        foreach ($n in 'SusClientId', 'SusClientIdValidation', 'PingID', 'AccountDomainSid') {
            Remove-ItemProperty -Path $key -Name $n -ErrorAction SilentlyContinue
        }
        Write-WFLog (tr 'log.wsus.reset' $(if ($old) { $old } else { '-' }))
        Start-Service -Name bits, wuauserv -ErrorAction SilentlyContinue
        $wua = "$env:SystemRoot\System32\wuauclt.exe"
        if (Test-Path $wua) { Invoke-WFNative -FilePath $wua -ArgumentList @('/resetauthorization', '/detectnow') -OkExitCodes @(0, 1) -Quiet | Out-Null }
        $uso = "$env:SystemRoot\System32\UsoClient.exe"
        if (Test-Path $uso) { Invoke-WFNative -FilePath $uso -ArgumentList @('StartScan') -OkExitCodes @(0, 1) -Quiet | Out-Null }
        Write-WFLog (tr 'log.wu.scan') Ok
    }
    'repair.print-spooler' = {
        Stop-Service -Name Spooler -Force -ErrorAction Stop
        $dir = "$env:SystemRoot\System32\spool\PRINTERS"
        $n = 0
        if (Test-Path $dir) {
            foreach ($f in Get-ChildItem -LiteralPath $dir -File -Force -ErrorAction SilentlyContinue) {
                try { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop; $n++ } catch { }
            }
        }
        Set-Service -Name Spooler -StartupType Automatic -ErrorAction SilentlyContinue
        Start-Service -Name Spooler -ErrorAction Stop
        Write-WFLog (tr 'log.spooler.cleared' $n) Ok
    }
    'repair.winget-upgrade' = {
        Invoke-WFNative -FilePath 'winget.exe' -ArgumentList @('upgrade', '--all', '--silent', '--accept-package-agreements', '--accept-source-agreements') -OkExitCodes @(0, -1978335189, -1978335212) | Out-Null
    }
    'repair.choco-upgrade' = {
        Invoke-WFChoco -ArgumentList @('upgrade', 'all', '-y', '--no-progress') | Out-Null
    }
    'repair.disk-cleanup' = {
        Invoke-WFNative -FilePath "$env:SystemRoot\System32\cleanmgr.exe" -ArgumentList @('/d', "$env:SystemDrive", '/VERYLOWDISK') -Quiet | Out-Null
    }
    'repair.winget-reset' = {
        $pkg = Get-AppxPackage -Name 'Microsoft.DesktopAppInstaller' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($pkg) { $pkg | Reset-AppxPackage -ErrorAction Stop }
        else { Add-AppxPackage -RegisterByFamilyName -MainPackage 'Microsoft.DesktopAppInstaller_8wekyb3d8bbwe' -ErrorAction Stop }
    }
    'repair.flush-dns' = {
        Invoke-WFNative -FilePath "$env:SystemRoot\System32\ipconfig.exe" -ArgumentList @('/flushdns') | Out-Null
    }
    'repair.network-reset' = {
        Invoke-WFNative -FilePath "$env:SystemRoot\System32\netsh.exe" -ArgumentList @('winsock', 'reset') | Out-Null
        Invoke-WFNative -FilePath "$env:SystemRoot\System32\netsh.exe" -ArgumentList @('int', 'ip', 'reset') -OkExitCodes @(0, 1) | Out-Null
        Write-WFLog (tr 'log.netReboot') Warn
    }
}

function Invoke-WFRepair {
    param([Parameter(Mandatory)][string]$Id)
    if (-not $script:RepairScripts.ContainsKey($Id)) { throw (tr 'err.repair' $Id) }
    & $script:RepairScripts[$Id]
}

function New-WFRestorePoint {
    Write-WFLog (tr 'log.rpCreating') Step
    try {
        $w = $null
        Checkpoint-Computer -Description ('WinForge {0:yyyy-MM-dd HH:mm}' -f (Get-Date)) -RestorePointType MODIFY_SETTINGS -ErrorAction Stop -WarningVariable w -WarningAction SilentlyContinue
        if ($w) { Write-WFLog (tr 'log.rpSkipped' ($w -join ' ')) Warn }
        else { Write-WFLog (tr 'log.rpCreated') Ok }
    } catch {
        # Izklopljena zaščita sistema (RPSessionInterval 0) - Windows javi zavajajoče "service is disabled".
        $protection = $null
        try { $protection = [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -Name RPSessionInterval -ErrorAction Stop).RPSessionInterval } catch { }
        if ($protection -eq 0) { Write-WFLog (tr 'log.rpDisabled') Warn }
        else { Write-WFLog (tr 'log.rpFailed' $_.Exception.Message) Warn }
    }
}
