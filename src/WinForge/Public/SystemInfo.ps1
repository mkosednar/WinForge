#region Informacije o sistemu
# En klik: najpomembnejši podatki o računalniku, Windows/licenci, Officeu, uporabniku, omrežju in varnosti.
# Samo branje (CIM, register, vgrajena orodja) - nič se ne spremeni in nič se ne pošlje v omrežje.

function New-WFInfoRow {
    param([string]$Label, $Value, [switch]$Mono, [string]$Tone = '', [switch]$Secret)
    if ($null -eq $Value -or "$Value".Trim() -eq '') { return }
    [pscustomobject]@{ Label = $Label; Value = [string]$Value; Mono = [bool]$Mono; Tone = $Tone; Secret = [bool]$Secret }
}

function Format-WFBytes {
    param([double]$Bytes)
    if ($Bytes -ge 1TB) { return ('{0:N1} TB' -f ($Bytes / 1TB)) }
    if ($Bytes -ge 1GB) { return ('{0:N0} GB' -f ($Bytes / 1GB)) }
    '{0:N0} MB' -f ($Bytes / 1MB)
}

function Get-WFCimSafe {
    param([string]$Class, [string]$Namespace = 'root/cimv2', [string]$Filter)
    try {
        $a = @{ ClassName = $Class; Namespace = $Namespace; ErrorAction = 'Stop'; OperationTimeoutSec = 20 }
        if ($Filter) { $a.Filter = $Filter }
        @(Get-CimInstance @a)
    } catch { @() }
}

function Get-WFRegValue {
    param([string]$Path, [string]$Name)
    try { (Get-ItemProperty -Path $Path -Name $Name -ErrorAction Stop).$Name } catch { $null }
}

function Get-WFMaskedKey {
    param([string]$Key)
    if (-not $Key) { return '' }
    # Skrit ključ je v celoti zakrit, da se ob »Pokaži ključ« jasno vidi razlika
    # (delni ključi XXXXX-...-ABCDE so vedno vidni, ker Windows hrani le zadnjih 5 znakov).
    if ($Key -match '^[\w-]+$') { return ($Key -replace '\w', [string][char]0x2022) }
    [string][char]0x2022 * 8
}

function Get-WFInstalledWindowsKey {
    <# Dekodira nameščeni ključ izdelka Windows iz HKLM\...\CurrentVersion\DigitalProductId (Windows 8+ format). #>
    try {
        $dpid = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name DigitalProductId -ErrorAction Stop).DigitalProductId
        if (-not $dpid -or $dpid.Length -lt 67) { return $null }
        $key = [int[]]$dpid[52..66]
        $isWin8 = [int][math]::Floor($key[14] / 6) -band 1
        $key[14] = ($key[14] -band 0xF7) -bor (($isWin8 -band 2) * 4)
        $chars = 'BCDFGHJKMPQRTVWXY2346789'
        $out = ''; $last = 0
        for ($i = 24; $i -ge 0; $i--) {
            $cur = 0
            for ($j = 14; $j -ge 0; $j--) {
                $cur = $cur * 256 + $key[$j]
                $key[$j] = [int][math]::Floor($cur / 24)
                $cur = $cur % 24
            }
            $out = $chars[$cur] + $out
            $last = $cur
        }
        if ($isWin8) {
            $tail = $out.Substring(1)
            if ($last -eq 0) { $out = 'N' + $tail }
            else {
                $kp1 = $out.Substring(1, $last)
                $idx = $tail.IndexOf($kp1)
                $out = $tail.Substring(0, $idx) + $kp1 + 'N' + $tail.Substring($idx + $kp1.Length)
            }
        }
        ($out.Substring(0, 5), $out.Substring(5, 5), $out.Substring(10, 5), $out.Substring(15, 5), $out.Substring(20, 5)) -join '-'
    } catch { $null }
}

function Get-WFSystemReport {
    <#
    .SYNOPSIS
    Zbere najpomembnejše informacije o računalniku (strojna oprema, Windows in licenca, Office,
    uporabnik, omrežje, varnost). Vrne sekcije z vrsticami; oznake so ključi prevodov (sys.*).
    Izpis: Format-WFSystemReport (besedilo ali HTML).
    #>
    [CmdletBinding()]
    param()
    $sections = New-Object System.Collections.Generic.List[object]
    $addSection = {
        param([string]$Id, [int]$Icon, [object[]]$Rows)
        $r = @($Rows | Where-Object { $_ })
        if ($r.Count) { $sections.Add([pscustomobject]@{ Id = $Id; Title = "sys.sec.$Id"; Icon = $Icon; Rows = $r }) }
    }

    $cs = Get-WFCimSafe Win32_ComputerSystem | Select-Object -First 1
    $os = Get-WFCimSafe Win32_OperatingSystem | Select-Object -First 1
    $bios = Get-WFCimSafe Win32_BIOS | Select-Object -First 1
    $board = Get-WFCimSafe Win32_BaseBoard | Select-Object -First 1
    $csp = Get-WFCimSafe Win32_ComputerSystemProduct | Select-Object -First 1

    #region Računalnik
    $rows = @()
    $rows += New-WFInfoRow 'sys.name' $env:COMPUTERNAME
    if ($cs) {
        $model = [string]$cs.Model
        if (-not $model.StartsWith([string]$cs.Manufacturer, 'OrdinalIgnoreCase')) { $model = ('{0} {1}' -f $cs.Manufacturer, $model) }
        $rows += New-WFInfoRow 'sys.model' $model.Trim()
    }
    if ($csp -and $csp.Version -and $csp.Version -notmatch 'System Version|To be filled|Default') { $rows += New-WFInfoRow 'sys.family' $csp.Version }
    if ($bios) { $rows += New-WFInfoRow 'sys.serial' $bios.SerialNumber -Mono }
    if ($board) { $rows += New-WFInfoRow 'sys.board' (('{0} {1}' -f $board.Manufacturer, $board.Product).Trim()) }
    if ($bios) {
        $bd = if ($bios.ReleaseDate) { ' (' + $bios.ReleaseDate.ToString('yyyy-MM-dd') + ')' } else { '' }
        $rows += New-WFInfoRow 'sys.bios' ('{0} {1}{2}' -f $bios.Manufacturer, $bios.SMBIOSBIOSVersion, $bd)
    }
    $fw = Get-WFRegValue 'HKLM:\SYSTEM\CurrentControlSet\Control' 'PEFirmwareType'
    if ($fw) { $rows += New-WFInfoRow 'sys.firmware' $(if ($fw -eq 2) { 'UEFI' } else { 'BIOS (Legacy)' }) }
    $sb = Get-WFRegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' 'UEFISecureBootEnabled'
    if ($null -ne $sb) { $rows += New-WFInfoRow 'sys.secureboot' $(if ($sb -eq 1) { '@sys.on' } else { '@sys.off' }) -Tone $(if ($sb -eq 1) { 'good' } else { 'warn' }) }
    if ($cs -and $null -ne $cs.PCSystemType) {
        $type = switch ([int]$cs.PCSystemType) { 1 { '@sys.pc.desktop' } 2 { '@sys.pc.laptop' } 3 { '@sys.pc.workstation' } 4 { '@sys.pc.server' } default { '' } }
        if ($type) { $rows += New-WFInfoRow 'sys.pctype' $type }
    }
    & $addSection 'computer' 0xE977 $rows
    #endregion

    #region Strojna oprema
    $rows = @()
    foreach ($cpu in Get-WFCimSafe Win32_Processor) {
        $rows += New-WFInfoRow 'sys.cpu' ('{0} · {1}C/{2}T' -f ($cpu.Name -replace '\s+', ' ').Trim(), $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors)
    }
    $mem = @(Get-WFCimSafe Win32_PhysicalMemory)
    if ($cs) {
        $speed = @($mem | Where-Object { $_.Speed } | ForEach-Object { $_.Speed } | Sort-Object -Descending)[0]
        $txt = Format-WFBytes $cs.TotalPhysicalMemory
        if ($mem.Count) { $txt += ' · ' + ('{{' + (New-WFTextRef 'sys.modules' @($mem.Count)) + '}}') }
        if ($speed) { $txt += " · $speed MT/s" }
        $rows += New-WFInfoRow 'sys.ram' $txt
    }
    foreach ($g in Get-WFCimSafe Win32_VideoController) {
        if ($g.Name -match 'Basic Display|Remote Desktop|Mirage') { continue }
        $rows += New-WFInfoRow 'sys.gpu' ('{0} · {1} {2}' -f $g.Name, '{{sys.driver}}', $g.DriverVersion)
    }
    foreach ($d in Get-WFCimSafe -Class MSFT_PhysicalDisk -Namespace 'root/Microsoft/Windows/Storage') {
        $media = switch ([int]$d.MediaType) { 3 { 'HDD' } 4 { 'SSD' } default { '' } }
        $bus = switch ([int]$d.BusType) { 17 { 'NVMe' } 11 { 'SATA' } 7 { 'USB' } 8 { 'RAID' } default { '' } }
        $kind = (@($media, $bus) | Where-Object { $_ }) -join ' '
        $rows += New-WFInfoRow 'sys.disk' ('{0} · {1}{2}' -f $d.FriendlyName.Trim(), (Format-WFBytes $d.Size), $(if ($kind) { " · $kind" } else { '' }))
    }
    foreach ($v in Get-WFCimSafe -Class Win32_LogicalDisk -Filter 'DriveType=3') {
        if (-not $v.Size) { continue }
        $pct = [math]::Round(100 * $v.FreeSpace / $v.Size)
        $rows += New-WFInfoRow ('@tr:' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes((@{ k = 'sys.volume'; a = @($v.DeviceID) } | ConvertTo-Json -Compress)))) `
            ('{{' + (New-WFTextRef 'sys.free' @((Format-WFBytes $v.FreeSpace), (Format-WFBytes $v.Size), $pct)) + '}}') -Tone $(if ($pct -lt 10) { 'bad' } elseif ($pct -lt 20) { 'warn' } else { '' })
    }
    $batt = Get-WFCimSafe Win32_Battery | Select-Object -First 1
    if ($batt) { $rows += New-WFInfoRow 'sys.battery' ('{0} %' -f $batt.EstimatedChargeRemaining) }
    & $addSection 'hardware' 0xE950 $rows
    #endregion

    #region Windows in licenca
    $rows = @()
    $cv = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    if ($os) {
        $rows += New-WFInfoRow 'sys.edition' $os.Caption.Replace('Microsoft ', '')
        $disp = Get-WFRegValue $cv 'DisplayVersion'; if (-not $disp) { $disp = Get-WFRegValue $cv 'ReleaseId' }
        $ubr = Get-WFRegValue $cv 'UBR'
        $rows += New-WFInfoRow 'sys.version' ('{0} · build {1}{2} · {3}' -f $disp, $os.BuildNumber, $(if ($null -ne $ubr) { ".$ubr" } else { '' }), $os.OSArchitecture)
        $rows += New-WFInfoRow 'sys.installed' $os.InstallDate.ToString('yyyy-MM-dd')
        $up = (Get-Date) - $os.LastBootUpTime
        $upDays = [int][math]::Floor($up.TotalDays); $upHours = $up.Hours; $bootAt = $os.LastBootUpTime.ToString('yyyy-MM-dd HH:mm')
        $rows += New-WFInfoRow 'sys.uptime' ('{{' + (New-WFTextRef 'sys.uptimeFmt' @($bootAt, $upDays, $upHours)) + '}}') `
            -Tone $(if ($up.TotalDays -ge 14) { 'warn' } else { '' })
    }
    $rows += New-WFInfoRow 'sys.productId' (Get-WFRegValue $cv 'ProductId') -Mono
    # Licenca Windows: aplikacija 55c92734-... = Windows
    # Ena poizvedba za vse licence s ključem (Windows + Office) - SoftwareLicensingProduct je počasen.
    $keyed = @(Get-WFCimSafe -Class SoftwareLicensingProduct -Filter 'PartialProductKey IS NOT NULL')
    $lic = $keyed | Where-Object { $_.ApplicationID -eq '55c92734-d682-4d71-983e-d6ec3f16059f' } | Select-Object -First 1
    if ($lic) {
        $st = switch ([int]$lic.LicenseStatus) { 1 { '@sys.lic.licensed' } 2 { '@sys.lic.oobGrace' } 3 { '@sys.lic.ootGrace' } 4 { '@sys.lic.nonGenuine' } 5 { '@sys.lic.notification' } 6 { '@sys.lic.extended' } default { '@sys.lic.unlicensed' } }
        $rows += New-WFInfoRow 'sys.activation' $st -Tone $(if ($lic.LicenseStatus -eq 1) { 'good' } else { 'bad' })
        $chan = ''
        if ($lic.Description -match 'RETAIL') { $chan = 'Retail' } elseif ($lic.Description -match 'OEM') { $chan = 'OEM' } elseif ($lic.Description -match 'VOLUME_KMSCLIENT') { $chan = 'Volume (KMS)' } elseif ($lic.Description -match 'VOLUME_MAK') { $chan = 'Volume (MAK)' } elseif ($lic.Description -match 'VOLUME') { $chan = 'Volume' }
        if ($chan) { $rows += New-WFInfoRow 'sys.channel' $chan }
        # Nameščeni ključ iz registra (DigitalProductId) - prikaže se le, če se ujema z delnim ključem licence.
        $full = Get-WFInstalledWindowsKey
        if ($full -and $full.EndsWith('-' + $lic.PartialProductKey)) { $rows += New-WFInfoRow 'sys.productKey' $full -Mono -Secret }
        else { $rows += New-WFInfoRow 'sys.partialKey' ('XXXXX-XXXXX-XXXXX-XXXXX-' + $lic.PartialProductKey) -Mono }
        if ($lic.LicenseStatus -eq 1 -and $lic.Description -match 'KMSCLIENT' -and $lic.GracePeriodRemaining) {
            $rows += New-WFInfoRow 'sys.kmsUntil' ((Get-Date).AddMinutes($lic.GracePeriodRemaining).ToString('yyyy-MM-dd'))
        }
    }
    # Ključ, vgrajen v strojno programsko opremo (OEM, Windows 8+): lastnikov ključ, prikazan skrito do klika.
    $svc = Get-WFCimSafe SoftwareLicensingService | Select-Object -First 1
    if ($svc -and $svc.OA3xOriginalProductKey) {
        $rows += New-WFInfoRow 'sys.oemKey' $svc.OA3xOriginalProductKey -Mono -Secret
        if ($svc.OA3xOriginalProductKeyDescription) { $rows += New-WFInfoRow 'sys.oemKeyType' $svc.OA3xOriginalProductKeyDescription }
    }
    & $addSection 'windows' 0xE8D7 $rows
    #endregion

    #region Microsoft Office
    $rows = @()
    $c2r = 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration'
    $ids = Get-WFRegValue $c2r 'ProductReleaseIds'
    if ($ids) {
        $rows += New-WFInfoRow 'sys.office.products' (($ids -split ',') -join ', ')
        $rows += New-WFInfoRow 'sys.office.version' ('{0} · {1}' -f (Get-WFRegValue $c2r 'VersionToReport'), (Get-WFRegValue $c2r 'Platform'))
        $chUrl = [string](Get-WFRegValue $c2r 'UpdateChannel'); if (-not $chUrl) { $chUrl = [string](Get-WFRegValue $c2r 'CDNBaseUrl') }
        $chMap = @{ '492350f6-3a01-4f97-b9c0-c7c6ddf67d60' = 'Current'; '55336b82-a18d-4dd6-b5f6-9e5095c314a6' = 'Monthly Enterprise'; '7ffbc6bf-bc32-4f92-8982-f9dd17fd3114' = 'Semi-Annual Enterprise'; '64256afe-f5d9-4f86-8936-8840a6a4f5be' = 'Current (Preview)'; '5440fd1f-7ecb-4221-8110-145efaa6372f' = 'Beta' }
        foreach ($g in $chMap.Keys) { if ($chUrl -match $g) { $rows += New-WFInfoRow 'sys.office.channel' $chMap[$g]; break } }
    }
    # Office z ključem (Retail/MAK/KMS) je v SoftwareLicensingProduct; naročnine Microsoft 365 so vezane na račun.
    foreach ($o in @($keyed | Where-Object { $_.Name -like 'Office*' })) {
        $st = if ($o.LicenseStatus -eq 1) { '@sys.lic.licensed' } else { '@sys.lic.unlicensed' }
        $rows += New-WFInfoRow (($o.Name -replace '^Office \d+,\s*', '') -replace '\s*edition$', '') $st -Tone $(if ($o.LicenseStatus -eq 1) { 'good' } else { 'warn' })
        $rows += New-WFInfoRow 'sys.partialKey' ('XXXXX-XXXXX-XXXXX-XXXXX-' + $o.PartialProductKey) -Mono
    }
    if ($ids -and $ids -match 'O365|M365') { $rows += New-WFInfoRow 'sys.office.license' '@sys.office.subscription' }
    & $addSection 'office' 0xE7C3 $rows
    #endregion

    #region Uporabnik
    $rows = @()
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $rows += New-WFInfoRow 'sys.user' $id.Name
    $isAdmin = (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    $inAdmins = $false
    try { $inAdmins = [bool](@($id.Groups | Where-Object { $_.Value -eq 'S-1-5-32-544' }).Count) } catch { }
    $rows += New-WFInfoRow 'sys.userType' $(if ($inAdmins) { '@sys.user.admin' } else { '@sys.user.standard' })
    $rows += New-WFInfoRow 'sys.elevated' $(if ($isAdmin) { '@sys.yes' } else { '@sys.no' })
    $rows += New-WFInfoRow 'sys.sid' $id.User.Value -Mono
    $msa = $null
    try { $msa = @(Get-ChildItem 'HKCU:\Software\Microsoft\IdentityCRL\UserExtendedProperties' -ErrorAction Stop | ForEach-Object { $_.PSChildName })[0] } catch { }
    if ($msa) { $rows += New-WFInfoRow 'sys.msa' $msa }
    $rows += New-WFInfoRow 'sys.profile' $env:USERPROFILE -Mono
    # Domena / Entra ID (Azure AD)
    if ($cs) {
        if ($cs.PartOfDomain) { $rows += New-WFInfoRow 'sys.domain' $cs.Domain }
        else { $rows += New-WFInfoRow 'sys.workgroup' $cs.Workgroup }
    }
    try {
        $ds = & "$env:SystemRoot\System32\dsregcmd.exe" /status 2>$null
        $get = { param($n) $l = $ds | Where-Object { $_ -match "^\s*$n\s*:" } | Select-Object -First 1; if ($l) { ($l -split ':', 2)[1].Trim() } }
        $aad = & $get 'AzureAdJoined'
        if ($aad) { $rows += New-WFInfoRow 'sys.entra' $(if ($aad -eq 'YES') { '@sys.yes' } else { '@sys.no' }) }
        $tenant = & $get 'TenantName'
        if ($tenant) { $rows += New-WFInfoRow 'sys.tenant' $tenant }
        $wpj = & $get 'WorkplaceJoined'
        if ($wpj -eq 'YES') { $rows += New-WFInfoRow 'sys.workplace' '@sys.yes' }
    } catch { }
    & $addSection 'user' 0xE77B $rows
    #endregion

    #region Omrežje
    $rows = @()
    # Win32_NetworkAdapterConfiguration je bistveno hitrejši od Get-NetIPConfiguration.
    $adapters = @{}
    foreach ($a in Get-WFCimSafe -Class Win32_NetworkAdapter -Filter 'NetConnectionStatus=2') { $adapters[[int]$a.Index] = $a }
    foreach ($c in Get-WFCimSafe -Class Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=TRUE') {
        $a = $adapters[[int]$c.Index]
        if (-not $a) { continue }
        $ip4 = @(for ($k = 0; $k -lt @($c.IPAddress).Count; $k++) {
            $addr = @($c.IPAddress)[$k]
            if ($addr -match '^\d+\.\d+\.\d+\.\d+$') {
                $mask = @($c.IPSubnet)[$k]
                $bits = if ($mask -match '^\d+\.\d+\.\d+\.\d+$') { (($mask.Split('.') | ForEach-Object { [Convert]::ToString([int]$_, 2) }) -join '').Replace('0', '').Length } else { $null }
                if ($null -ne $bits) { "$addr/$bits" } else { $addr }
            }
        })
        if (-not $ip4.Count) { continue }
        $parts = @($ip4 -join ', ')
        $gw = @($c.DefaultIPGateway | Where-Object { $_ -match '^\d+\.\d+\.\d+\.\d+$' })
        if ($gw.Count) { $parts += '{{sys.gateway}}' + ' ' + ($gw -join ', ') }
        $dns = @($c.DNSServerSearchOrder | Where-Object { $_ })
        if ($dns.Count) { $parts += 'DNS ' + ($dns -join ', ') }
        if ($c.DHCPEnabled) { $parts += 'DHCP' }
        $parts += 'MAC ' + $c.MACAddress
        $speed = if ($a.Speed -and [double]$a.Speed -gt 0 -and [double]$a.Speed -lt 1e12) { ' ({0:N0} Mbps)' -f ([double]$a.Speed / 1e6) } else { '' }
        $label = if ($a.NetConnectionID) { $a.NetConnectionID } else { $a.Name }
        $rows += New-WFInfoRow ($label + $speed) ($parts -join "`n") -Mono
    }
    try {
        $wifi = (& "$env:SystemRoot\System32\netsh.exe" wlan show interfaces 2>$null) | Where-Object { $_ -match '^\s+SSID\s+:' } | Select-Object -First 1
        if ($wifi) { $rows += New-WFInfoRow 'sys.wifi' (($wifi -split ':', 2)[1].Trim()) }
    } catch { }
    & $addSection 'network' 0xE839 $rows
    #endregion

    #region Varnost
    $rows = @()
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        $rows += New-WFInfoRow 'sys.defender' $(if ($mp.RealTimeProtectionEnabled) { '@sys.on' } else { '@sys.off' }) -Tone $(if ($mp.RealTimeProtectionEnabled) { 'good' } else { 'bad' })
        if ($mp.AntivirusSignatureLastUpdated) {
            $age = [int]((Get-Date) - $mp.AntivirusSignatureLastUpdated).TotalDays
            $rows += New-WFInfoRow 'sys.signatures' ($mp.AntivirusSignatureLastUpdated.ToString('yyyy-MM-dd')) -Tone $(if ($age -gt 7) { 'warn' } else { '' })
        }
    } catch { }
    foreach ($av in Get-WFCimSafe -Class AntiVirusProduct -Namespace 'root/SecurityCenter2') {
        if ($av.displayName -notmatch 'Windows Defender|Microsoft Defender') { $rows += New-WFInfoRow 'sys.antivirus' $av.displayName }
    }
    # Požarni zid iz registra (hitreje od Get-NetFirewallProfile); politika skupine ima prednost.
    $fwParts = @(); $fwOff = $false
    foreach ($fp in @(@('Domain', 'DomainProfile'), @('Private', 'StandardProfile'), @('Public', 'PublicProfile'))) {
        $en = Get-WFRegValue "HKLM:\SOFTWARE\Policies\Microsoft\WindowsFirewall\$($fp[1])" 'EnableFirewall'
        if ($null -eq $en) { $en = Get-WFRegValue "HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\$($fp[1])" 'EnableFirewall' }
        if ($null -eq $en) { continue }
        if ($en -ne 1) { $fwOff = $true }
        $fwParts += '{0}: {1}' -f $fp[0], $(if ($en -eq 1) { '{{sys.on}}' } else { '{{sys.off}}' })
    }
    if ($fwParts.Count) { $rows += New-WFInfoRow 'sys.firewall' ($fwParts -join ' · ') -Tone $(if ($fwOff) { 'warn' } else { 'good' }) }
    # BitLocker: brez skrbniških pravic prek lupine (System.Volume.BitLockerProtection).
    $bl = $null
    try {
        $v = Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction Stop
        $bl = if ($v.ProtectionStatus -eq 'On') { 'on' } elseif ($v.VolumeStatus -eq 'FullyDecrypted') { 'off' } else { 'partial' }
    } catch {
        try {
            # 1/6 vklopljen, 2/0 izklopljen, 3/4 šifriranje/dešifriranje, 5 začasno ustavljen, 8 čaka na aktivacijo
            $p = (New-Object -ComObject Shell.Application).NameSpace($env:SystemDrive + '\').Self.ExtendedProperty('System.Volume.BitLockerProtection')
            if ($null -ne $p) {
                $bl = switch ([int]$p) { 1 { 'on' } 6 { 'on' } 0 { 'off' } 2 { 'off' } 5 { 'suspended' } 8 { 'waiting' } default { 'partial' } }
            }
        } catch { }
    }
    if ($bl) { $rows += New-WFInfoRow ('@tr:' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes((@{ k = 'sys.bitlocker'; a = @($env:SystemDrive) } | ConvertTo-Json -Compress)))) "@sys.bl.$bl" -Tone $(if ($bl -eq 'on') { 'good' } else { 'warn' }) }
    $tpm = Get-WFCimSafe -Class Win32_Tpm -Namespace 'root/cimv2/Security/MicrosoftTpm' | Select-Object -First 1
    if ($tpm) {
        $ver = ([string]$tpm.SpecVersion -split ',')[0].Trim()
        $rows += New-WFInfoRow 'sys.tpm' ('{0} · {1}' -f $ver, $(if ($tpm.IsEnabled_InitialValue) { '{{sys.on}}' } else { '{{sys.off}}' })) -Tone $(if ($tpm.IsEnabled_InitialValue) { 'good' } else { 'warn' })
    } elseif (-not (Test-WFAdmin)) {
        $rows += New-WFInfoRow 'sys.tpm' '@sys.needsAdmin'
    }
    $uac = Get-WFRegValue 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' 'EnableLUA'
    if ($null -ne $uac) { $rows += New-WFInfoRow 'sys.uac' $(if ($uac -eq 1) { '@sys.on' } else { '@sys.off' }) -Tone $(if ($uac -eq 1) { 'good' } else { 'bad' }) }
    $reboot = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or
              (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
    $rows += New-WFInfoRow 'sys.reboot' $(if ($reboot) { '@sys.yes' } else { '@sys.no' }) -Tone $(if ($reboot) { 'warn' } else { '' })
    try {
        $hf = Get-HotFix -ErrorAction Stop | Where-Object { $_.InstalledOn } | Sort-Object InstalledOn -Descending | Select-Object -First 1
        if ($hf) {
            $age = [int]((Get-Date) - $hf.InstalledOn).TotalDays
            $rows += New-WFInfoRow 'sys.lastUpdate' ('{0} · {1}' -f $hf.InstalledOn.ToString('yyyy-MM-dd'), $hf.HotFixID) -Tone $(if ($age -gt 45) { 'warn' } else { '' })
        }
    } catch { }
    & $addSection 'security' 0xEA18 $rows
    #endregion

    [pscustomobject]@{ Created = Get-Date; Computer = $env:COMPUTERNAME; Sections = $sections.ToArray() }
}

function Get-WFPublicIp {
    <# Javni IP (IPv4 in, če obstaja, IPv6) pri api.ipify.org - le na izrecno zahtevo uporabnika. #>
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
    $r = @{ V4 = $null; V6 = $null }
    try { $r.V4 = (Invoke-RestMethod -Uri 'https://api.ipify.org?format=json' -UseBasicParsing -TimeoutSec 8).ip } catch { }
    try {
        $any = (Invoke-RestMethod -Uri 'https://api64.ipify.org?format=json' -UseBasicParsing -TimeoutSec 8).ip
        if ($any -and $any -match ':') { $r.V6 = $any }
    } catch { }
    foreach ($k in 'V4', 'V6') { if ($r[$k] -and -not ($r[$k] -as [Net.IPAddress])) { $r[$k] = $null } }
    $r
}

function Get-WFInfoLabel {
    param($Row)
    if ($Row.Label -match '^sys\.') { return (Get-WFString $Row.Label) }
    [string](Resolve-WFTextArg $Row.Label)
}

function Get-WFInfoValueText {
    param($Row, [switch]$RevealSecrets)
    if ($Row.Secret -and -not $RevealSecrets) { return (Get-WFMaskedKey $Row.Value) }
    $v = [string]$Row.Value
    if ($v.StartsWith('@')) { return [string](Resolve-WFTextArg $v) }
    # Prevodljivi deli vrednosti: {{ključ}} ali {{@tr:...}} - prevedejo se ob vsakem izrisu.
    [regex]::Replace($v, '\{\{([^}]+)\}\}', {
        param($m)
        $k = $m.Groups[1].Value
        if ($k.StartsWith('@')) { [string](Resolve-WFTextArg $k) } else { Get-WFString $k }
    })
}

function Format-WFSystemReport {
    <#
    .SYNOPSIS
    Izpiše poročilo Get-WFSystemReport kot besedilo ali HTML v trenutnem jeziku.
    Skriti podatki (ključ OEM) so zakriti, razen z -RevealSecrets.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory, ValueFromPipeline)]$Report, [ValidateSet('Text', 'Html')][string]$As = 'Text', [switch]$RevealSecrets)
    process {
        $title = Get-WFString 'sys.report.title' $Report.Computer
        $stamp = $Report.Created.ToString('yyyy-MM-dd HH:mm')
        $brand = Get-WFBranding
        $sign = if ($brand) { '{0} · {1}' -f (Get-WFText $brand.signature), (Get-WFText $brand.role) } else { '' }
        if ($As -eq 'Text') {
            $sb = New-Object Text.StringBuilder
            [void]$sb.AppendLine($title).AppendLine($stamp).AppendLine()
            foreach ($s in $Report.Sections) {
                $h = Get-WFString $s.Title
                [void]$sb.AppendLine($h.ToUpper()).AppendLine(('-' * $h.Length))
                foreach ($r in $s.Rows) {
                    $label = Get-WFInfoLabel $r
                    $val = (Get-WFInfoValueText $r -RevealSecrets:$RevealSecrets) -replace "`n", ("`n" + (' ' * 36))
                    [void]$sb.AppendLine(('{0,-34}  {1}' -f $label, $val))
                }
                [void]$sb.AppendLine()
            }
            [void]$sb.AppendLine("WinForge · $sign")
            return $sb.ToString()
        }
        $enc = { param($t) [Net.WebUtility]::HtmlEncode([string]$t) -replace "`n", '<br>' }
        $html = New-Object Text.StringBuilder
        [void]$html.Append('<!DOCTYPE html><html><head><meta charset="utf-8"><title>' + (& $enc $title) + '</title><style>')
        [void]$html.Append('body{font-family:"Segoe UI",sans-serif;background:#f5f6f8;color:#1c1f26;margin:0;padding:32px}h1{margin:0;font-size:24px}.sub{color:#6b7280;margin:4px 0 24px}')
        [void]$html.Append('.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(420px,1fr));gap:16px}.card{background:#fff;border:1px solid #e3e6eb;border-radius:12px;padding:16px 20px}')
        [void]$html.Append('h2{font-size:15px;color:#3b6fe0;margin:0 0 10px}table{border-collapse:collapse;width:100%}td{padding:5px 0;vertical-align:top;font-size:13px}td.k{color:#6b7280;width:42%;padding-right:12px}')
        [void]$html.Append('.mono{font-family:Consolas,monospace}.good{color:#16a34a}.warn{color:#b45309}.bad{color:#dc2626;font-weight:600}footer{margin-top:24px;color:#6b7280;font-size:12px}</style></head><body>')
        [void]$html.Append('<h1>' + (& $enc $title) + '</h1><div class="sub">' + $stamp + '</div><div class="grid">')
        foreach ($s in $Report.Sections) {
            [void]$html.Append('<div class="card"><h2>' + (& $enc (Get-WFString $s.Title)) + '</h2><table>')
            foreach ($r in $s.Rows) {
                $label = Get-WFInfoLabel $r
                $cls = (@($(if ($r.Mono) { 'mono' }), $r.Tone) | Where-Object { $_ }) -join ' '
                [void]$html.Append('<tr><td class="k">' + (& $enc $label) + '</td><td class="' + $cls + '">' + (& $enc (Get-WFInfoValueText $r -RevealSecrets:$RevealSecrets)) + '</td></tr>')
            }
            [void]$html.Append('</table></div>')
        }
        [void]$html.Append('</div><footer>WinForge · ' + (& $enc $sign) + '</footer></body></html>')
        $html.ToString()
    }
}
#endregion
