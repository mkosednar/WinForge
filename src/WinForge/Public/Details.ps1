function Get-WFTweakDetail {
    <#
    .SYNOPSIS
    Za vsako akcijo tweaka vrne cilj, želeno in trenutno vrednost ter ali je uveljavljena.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Id)
    $t = Get-WFCatalog -Kind Tweaks | Where-Object id -eq $Id | Select-Object -First 1
    if (-not $t) { return }
    foreach ($a in $t.actions) {
        $state = Get-WFActionState $a
        [pscustomobject]@{
            Type    = $a.type
            Target  = Get-WFActionTarget $a
            Desired = Get-WFActionDesired $a
            Current = Get-WFActionCurrent $a $state
            Applied = Test-WFActionApplied $a $state
        }
    }
}

function Get-WFWingetInfo {
    <#
    .SYNOPSIS
    Podatki iz uradnega winget manifesta: izdajatelj, različica, licenca, URL in SHA256 namestitvenega programa.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Id)
    $lines = @()
    try {
        $lines = Invoke-WFNative -FilePath 'winget.exe' -ArgumentList @('show', '--id', $Id, '--exact', '--source', 'winget', '--accept-source-agreements') -Quiet -PassThru
    } catch { }
    $map = [ordered]@{}
    foreach ($l in $lines) {
        if ($l -match '^\s{0,2}([A-Za-z][A-Za-z0-9 ]+?):\s+(\S.*)$') {
            $k = $Matches[1].Trim()
            if (-not $map.Contains($k)) { $map[$k] = $Matches[2].Trim() }
        }
    }
    $get = { param($k) if ($map.Contains($k)) { $map[$k] } else { '' } }
    [pscustomobject]@{
        Id              = $Id
        Found           = [bool]$map.Contains('Version')
        Version         = & $get 'Version'
        Publisher       = & $get 'Publisher'
        PublisherUrl    = & $get 'Publisher Url'
        Author          = & $get 'Author'
        Homepage        = & $get 'Homepage'
        License         = & $get 'License'
        InstallerType   = & $get 'Installer Type'
        InstallerUrl    = & $get 'Installer Url'
        InstallerSha256 = (& $get 'Installer SHA256').ToLower()
        ReleaseDate     = & $get 'Release Date'
    }
}

function Test-WFWingetInstaller {
    <#
    .SYNOPSIS
    Prenese namestitveni program (ne zažene ga), izračuna SHA256, primerja z manifestom
    in prebere Authenticode podpis izdajatelja. Začasne datoteke izbriše.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Id)
    Write-WFLog (tr 'log.verifyStart' $Id) Step
    $dir = Join-Path $env:TEMP ('winforge-verify-{0}' -f [guid]::NewGuid())
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    try {
        $null = Invoke-WFNative -FilePath 'winget.exe' -ArgumentList @('download', '--id', $Id, '--exact', '--source', 'winget', '-d', $dir,
            '--skip-dependencies', '--accept-package-agreements', '--accept-source-agreements') -Quiet
        $files = @(Get-ChildItem $dir -Recurse -File | Where-Object { $_.Extension -notin '.yaml', '.yml' } | Sort-Object Length -Descending)
        if ($files.Count -eq 0) { throw (tr 'err.noInstaller') }
        $file = $files[0]

        # Pričakovani SHA256 iz manifesta, ki ga winget shrani poleg datoteke.
        $expected = @()
        foreach ($y in Get-ChildItem $dir -Recurse -File -Include *.yaml, *.yml) {
            foreach ($m in Select-String -Path $y.FullName -Pattern 'InstallerSha256:\s*([0-9A-Fa-f]{64})') { $expected += $m.Matches[0].Groups[1].Value.ToLower() }
        }
        $actual = (Get-FileHash $file.FullName -Algorithm SHA256).Hash.ToLower()
        $sig = Get-AuthenticodeSignature -FilePath $file.FullName
        $cert = $sig.SignerCertificate
        $ts = $sig.TimeStamperCertificate
        $result = [pscustomobject]@{
            Id              = $Id
            File            = $file.Name
            SizeMB          = [math]::Round($file.Length / 1MB, 1)
            Sha256          = $actual
            ExpectedSha256  = ($expected | Select-Object -Unique) -join ', '
            HashMatch       = ($expected -contains $actual)
            SignatureStatus = $sig.Status.ToString()
            Signer          = $(if ($cert) { $cert.Subject } else { '' })
            Issuer          = $(if ($cert) { $cert.Issuer } else { '' })
            Thumbprint      = $(if ($cert) { $cert.Thumbprint } else { '' })
            ValidTo         = $(if ($cert) { $cert.NotAfter.ToString('yyyy-MM-dd') } else { '' })
            TimeStamper     = $(if ($ts) { $ts.Subject } else { '' })
        }
        $level = if ($result.HashMatch -and $result.SignatureStatus -eq 'Valid') { 'Ok' } else { 'Warn' }
        Write-WFLog (tr 'log.verifyDone' $Id $(if ($result.HashMatch) { 'OK' } else { 'MISMATCH' }) $result.SignatureStatus) $level
        $result
    } finally {
        Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function ConvertTo-WFVersion {
    param([string]$Text)
    if ($Text -match '^(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:\.(\d+))?') {
        $parts = @(1..4 | ForEach-Object { if ($Matches[$_]) { [int]$Matches[$_] } else { 0 } })
        return New-Object Version $parts[0], $parts[1], $parts[2], $parts[3]
    }
    New-Object Version 0, 0
}

function Get-WFChocoInfo {
    <#
    .SYNOPSIS
    Podatki o Chocolatey paketu iz uradnega community.chocolatey.org API-ja: moderacija, avtomatski test,
    validacija, VirusTotal pregled, SHA512 paketa, avtorji in izvorna koda paketa. Chocolatey ni potreben.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Id)
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
    $odataId = "'{0}'" -f $Id.Replace("'", "''")
    # Paketi z več vejami (npr. chocolatey 1.x in 2.x) so objavljeni prepleteno, zato ne vzamemo
    # zadnje objavljene, ampak najvišjo različico med nedavnimi stabilnimi izdajami.
    $u = 'https://community.chocolatey.org/api/v2/FindPackagesById()?id={0}&$orderby=Published%20desc&$top=20' -f [uri]::EscapeDataString($odataId)
    try {
        $entries = @(Invoke-RestMethod -Uri $u -UseBasicParsing -TimeoutSec 30)
    } catch {
        return [pscustomobject]@{ Id = $Id; Found = $false; Error = $_.Exception.Message }
    }
    $pick = $null; $best = $null
    foreach ($e in $entries) {
        if ($null -eq $e -or -not $e.PSObject.Properties['properties']) { continue }
        $pre = $e.properties.SelectSingleNode("*[local-name()='IsPrerelease']")
        if ($pre -and $pre.InnerText -eq 'true') { continue }
        $v = ConvertTo-WFVersion $e.properties.SelectSingleNode("*[local-name()='Version']").InnerText
        if ($null -eq $best -or $v -gt $best) { $best = $v; $pick = $e }
    }
    if (-not $pick) { return [pscustomobject]@{ Id = $Id; Found = $false; Error = '' } }
    $props = $pick.properties
    $g = { param($n) $node = $props.SelectSingleNode("*[local-name()='$n']"); if ($node) { $node.InnerText.Trim() } else { '' } }
    $date = { param($s) if ($s) { try { ([datetime]$s).ToString('yyyy-MM-dd') } catch { $s } } else { '' } }
    $authors = ''
    try { $authors = (@($pick.author) | ForEach-Object { $_.name }) -join ', ' } catch { }
    [pscustomobject]@{
        Id               = $Id
        Found            = $true
        Error            = ''
        Version          = & $g 'Version'
        Title            = & $g 'Title'
        Authors          = $authors
        Published        = & $date (& $g 'Published')
        Status           = & $g 'PackageStatus'
        ApprovedDate     = & $date (& $g 'PackageApprovedDate')
        TestStatus       = & $g 'PackageTestResultStatus'
        ValidationStatus = & $g 'PackageValidationResultStatus'
        ScanStatus       = & $g 'PackageScanStatus'
        Hash             = & $g 'PackageHash'
        HashAlgorithm    = & $g 'PackageHashAlgorithm'
        Downloads        = & $g 'DownloadCount'
        ProjectUrl       = & $g 'ProjectUrl'
        PackageSourceUrl = & $g 'PackageSourceUrl'
        GalleryUrl       = & $g 'GalleryDetailsUrl'
        LicenseUrl       = & $g 'LicenseUrl'
    }
}

function Get-WFAppxDetail {
    <#
    .SYNOPSIS
    Podatki o nameščenem Appx paketu: izdajatelj, različica, vrsta podpisa.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)
    $p = if (Test-WFAdmin) { Get-AppxPackage -AllUsers -Name $Name -ErrorAction SilentlyContinue } else { Get-AppxPackage -Name $Name -ErrorAction SilentlyContinue }
    $p = @($p) | Select-Object -First 1
    if (-not $p) { return [pscustomobject]@{ Name = $Name; Installed = $false } }
    [pscustomobject]@{
        Name            = $Name
        Installed       = $true
        Publisher       = $p.Publisher
        Version         = $p.Version
        SignatureKind   = $p.SignatureKind.ToString()
        NonRemovable    = [bool](Get-WFProp $p 'NonRemovable' $false)
        PackageFullName = $p.PackageFullName
        InstallLocation = $p.InstallLocation
    }
}
