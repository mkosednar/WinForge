function Get-WFTweakStatus {
    <#
    .SYNOPSIS
    Za vsak tweak vrne stanje: Applied, Partial, NotApplied ali NotApplicable.
    #>
    [CmdletBinding()]
    param([string[]]$Id)
    $build = Get-WFOSBuild
    foreach ($t in Get-WFCatalog -Kind Tweaks) {
        if ($Id -and $Id -notcontains $t.id) { continue }
        $status = 'NotApplicable'
        if (Test-WFApplicable $t $build) {
            $applied = 0; $total = 0
            foreach ($a in $t.actions) {
                $r = Test-WFActionApplied $a (Get-WFActionState $a)
                if ($null -eq $r) { continue }
                $total++
                if ($r) { $applied++ }
            }
            $status = if ($total -eq 0) { 'NotApplicable' } elseif ($applied -eq $total) { 'Applied' } elseif ($applied -eq 0) { 'NotApplied' } else { 'Partial' }
        }
        [pscustomobject]@{ Id = $t.id; Name = (Get-WFItemName $t); Category = $t.category; Status = $status }
    }
}

function Test-WFWinget { [bool](Get-Command winget.exe -ErrorAction SilentlyContinue) }

function Get-WFInstalledWingetIds {
    $tmp = Join-Path $env:TEMP ('winforge-export-{0}.json' -f [guid]::NewGuid())
    try {
        try { $null = Invoke-WFNative -FilePath 'winget.exe' -ArgumentList @('export', '-o', $tmp, '--accept-source-agreements') -Quiet -OkExitCodes @(0, -1978335226, -1978335222) } catch { }
        if (-not (Test-Path $tmp)) { return @() }
        $j = Get-Content $tmp -Raw -Encoding UTF8 | ConvertFrom-Json
        @($j.Sources | ForEach-Object { $_.Packages } | ForEach-Object { $_.PackageIdentifier })
    } finally { Remove-Item $tmp -ErrorAction SilentlyContinue }
}

function Get-WFPortableChocoRoot { Join-Path $script:DataRoot 'choco' }

function Get-WFChocoRoot {
    # 1) Sistemski Chocolatey (proces, zagnan pred namestitvijo, nima spremenljivke okolja - preverimo tudi strojno in privzeto pot).
    # Spremenljivko procesa preverimo samo, če ne kaže na naš prenosni Chocolatey (Invoke-WFChoco jo nastavi začasno).
    $portable = Get-WFPortableChocoRoot
    foreach ($root in @($env:ChocolateyInstall, [Environment]::GetEnvironmentVariable('ChocolateyInstall', 'Machine'), "$env:ProgramData\chocolatey")) {
        if ($root -and $root.TrimEnd('\') -ne $portable -and (Test-Path (Join-Path $root 'choco.exe'))) { return $root }
    }
    # 2) Prenosni Chocolatey, ki ga upravlja WinForge.
    if (Test-Path (Join-Path $portable 'choco.exe')) { return $portable }
    $null
}

function Get-WFChocoMode {
    <# 'system', 'portable' ali $null (ni nameščen). #>
    $root = Get-WFChocoRoot
    if (-not $root) { return $null }
    if ($root.TrimEnd('\') -eq (Get-WFPortableChocoRoot)) { 'portable' } else { 'system' }
}

function Get-WFChocoExe {
    $root = Get-WFChocoRoot
    if ($root) { Join-Path $root 'choco.exe' } else { $null }
}

function Test-WFWebOnly {
    <# Aplikacija ni v nobenem upravitelju paketov - na voljo le prenos z uradne strani (polje "homepage"). #>
    param($App)
    -not (Get-WFPackageId $App 'winget') -and -not (Get-WFPackageId $App 'choco') -and [bool](Get-WFProp $App 'homepage' '')
}

function Get-WFPackageId {
    <# ID paketa za izbrani upravitelj (winget = ID kataloga, choco = polje "choco"). #>
    param([Parameter(Mandatory)]$App, [ValidateSet('winget', 'choco')][string]$PackageManager = 'winget')
    if ($PackageManager -eq 'choco') { return [string](Get-WFProp $App 'choco' '') }
    # Polje "winget" je neobvezno: brez njega je winget ID enak ID-ju kataloga, "" pomeni "ni v winget".
    if ($App.PSObject.Properties['winget']) { return [string]$App.winget }
    $App.id
}

function Get-WFAppUpdates {
    <#
    .SYNOPSIS
    Razpoložljive posodobitve za aplikacije iz kataloga: hashtable ID kataloga -> { Current; Available }.
    winget: tabela "winget upgrade"; Chocolatey: "choco outdated -r" (name|current|available|pinned).
    #>
    [CmdletBinding()]
    param([ValidateSet('winget', 'choco')][string]$PackageManager = 'winget')
    $byPkg = @{}
    foreach ($a in Get-WFCatalog -Kind Apps) { $p = Get-WFPackageId $a $PackageManager; if ($p) { $byPkg[$p] = $a.id } }
    $r = @{}
    if ($PackageManager -eq 'choco') {
        if (-not (Get-WFChocoRoot)) { return $r }
        $lines = @()
        try { $lines = Invoke-WFChoco -ArgumentList @('outdated', '-r', '--ignore-unfound') -Quiet -PassThru -OkExitCodes @(0, 2) } catch { return $r }
        foreach ($l in $lines) {
            $f = $l.Split('|')
            if ($f.Count -ge 3 -and $byPkg.ContainsKey($f[0]) -and $f[1] -ne $f[2]) {
                $r[$byPkg[$f[0]]] = [pscustomobject]@{ Current = $f[1]; Available = $f[2] }
            }
        }
        return $r
    }
    if (-not (Test-WFWinget)) { return $r }
    $lines = @()
    try { $lines = Invoke-WFNative -FilePath 'winget.exe' -ArgumentList @('upgrade', '--source', 'winget', '--accept-source-agreements') -Quiet -PassThru -OkExitCodes @(0, -1978335212) } catch { return $r }
    ConvertFrom-WFWingetUpgrade -Lines $lines -ByPackage $byPkg
}

function ConvertFrom-WFWingetUpgrade {
    <# Razčleni tabelo "winget upgrade" -> hashtable ID kataloga -> { Current; Available }. #>
    param([string[]]$Lines, [hashtable]$ByPackage)
    $r = @{}
    $lines = $Lines; $byPkg = $ByPackage
    # Glava tabele določa začetke stolpcev; vrstice z drugačno poravnavo (široki znaki) poiščemo po ID-ju.
    $hdr = $lines | Where-Object { $_ -match '^\s*Name\s+Id\s+Version\s+Available' } | Select-Object -First 1
    if (-not $hdr) { return $r }
    $iId = $hdr.IndexOf(' Id ') + 1; $iVer = $hdr.IndexOf(' Version ') + 1; $iAv = $hdr.IndexOf(' Available') + 1
    $inTable = $false
    foreach ($l in $lines) {
        if ($l -eq $hdr) { $inTable = $true; continue }
        if (-not $inTable -or $l -match '^-{5,}') { continue }
        if (-not $l.Trim()) { $inTable = $false; continue }
        $id = $null; $cur = $null; $av = $null
        if ($l.Length -gt $iAv) {
            $id = $l.Substring($iId, $iVer - $iId).Trim()
            $cur = $l.Substring($iVer, $iAv - $iVer).Trim()
            $av = ($l.Substring($iAv).Trim() -split '\s+')[0]
        }
        if (-not $id -or -not $byPkg.ContainsKey($id)) {
            # Rezerva: poišči znan ID kot samostojen žeton v vrstici.
            foreach ($k in $byPkg.Keys) {
                $m = [regex]::Match($l, '\s' + [regex]::Escape($k) + '\s+(.+?)\s{2,}(\S+)')
                if ($m.Success) { $id = $k; $cur = $m.Groups[1].Value.Trim(); $av = $m.Groups[2].Value; break }
            }
        }
        if ($id -and $byPkg.ContainsKey($id) -and $av) { $r[$byPkg[$id]] = [pscustomobject]@{ Current = $cur; Available = $av } }
    }
    $r
}

function Get-WFAppStatus {
    <#
    .SYNOPSIS
    Hashtable: ID kataloga -> Installed / Update / NotInstalled / NotInChoco / NotInWinget.
    "Update" = nameščeno, na voljo je novejša različica (podaj -Updates iz Get-WFAppUpdates).
    Vrne $null, če izbrani upravitelj paketov (winget ali Chocolatey) ni nameščen.
    #>
    [CmdletBinding()]
    param([ValidateSet('winget', 'choco')][string]$PackageManager = 'winget', [hashtable]$Updates)
    $r = @{}
    if ($PackageManager -eq 'choco') {
        $root = Get-WFChocoRoot
        if (-not $root) { Write-WFLog (tr 'log.noChoco') Warn; return $null }
        # Vsak nameščen paket ima mapo lib\<id> - hitreje in zanesljiveje kot razčlenjevanje "choco list".
        $installed = @{}
        foreach ($d in Get-ChildItem (Join-Path $root 'lib') -Directory -ErrorAction SilentlyContinue) { $installed[$d.Name] = $true }
        foreach ($a in Get-WFCatalog -Kind Apps) {
            $cid = Get-WFPackageId $a 'choco'
            $r[$a.id] = if (Test-WFWebOnly $a) { 'WebOnly' } elseif (-not $cid) { 'NotInChoco' } elseif ($installed.ContainsKey($cid)) { 'Installed' } else { 'NotInstalled' }
        }
        Set-WFUpdateStatus $r $Updates
        return $r
    }
    if (-not (Test-WFWinget)) { Write-WFLog (tr 'log.noWinget') Warn; return $null }
    $installed = @{}
    foreach ($id in Get-WFInstalledWingetIds) { $installed[$id] = $true }
    foreach ($a in Get-WFCatalog -Kind Apps) {
        $wid = Get-WFPackageId $a 'winget'
        $r[$a.id] = if (Test-WFWebOnly $a) { 'WebOnly' } elseif (-not $wid) { 'NotInWinget' } elseif ($installed.ContainsKey($wid)) { 'Installed' } else { 'NotInstalled' }
    }
    Set-WFUpdateStatus $r $Updates
    $r
}

function Set-WFUpdateStatus {
    # Aplikacije s posodobitvijo so zagotovo nameščene (tudi če jih "winget export" ni zaznal).
    param([hashtable]$Status, [hashtable]$Updates)
    if (-not $Updates) { return }
    foreach ($id in $Updates.Keys) {
        if ($Status.ContainsKey($id) -and $Status[$id] -notin 'NotInChoco', 'NotInWinget', 'WebOnly') { $Status[$id] = 'Update' }
    }
}

function Get-WFDebloatStatus {
    <#
    .SYNOPSIS
    Hashtable: ime Appx paketa -> Installed / Removed.
    #>
    [CmdletBinding()]
    param()
    $present = @{}
    $isAdmin = Test-WFAdmin
    $pkgs = if ($isAdmin) { Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue } else { Get-AppxPackage -ErrorAction SilentlyContinue }
    foreach ($p in $pkgs) { $present[$p.Name] = $true }
    if ($isAdmin) {
        foreach ($p in (Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue)) { $present[$p.DisplayName] = $true }
    }
    $r = @{}
    foreach ($d in Get-WFCatalog -Kind Debloat) { $r[$d.id] = if ($present.ContainsKey($d.id)) { 'Installed' } else { 'Removed' } }
    $r
}
