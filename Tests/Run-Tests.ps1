#Requires -Version 5.1
<#
.SYNOPSIS
Samostojni testi (brez Pesterja). Spreminjajo samo testni ključ HKCU:\Software\WinForgeTest.
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Import-Module (Join-Path $root 'src\WinForge\WinForge.psd1') -Force
$env:WINFORGE_NOLOG = '1'   # testi ne pišejo v pravi dnevnik (%ProgramData%\WinForge\logs)
$mod = Get-Module WinForge

$script:Pass = 0; $script:Fail = 0
function Test-Case([string]$Name, [scriptblock]$Body) {
    try { & $Body; $script:Pass++; Write-Host "  [PASS] $Name" -ForegroundColor Green }
    catch { $script:Fail++; Write-Host "  [FAIL] $Name`n         $($_.Exception.Message)" -ForegroundColor Red }
}
function Assert([bool]$Condition, [string]$Message = 'Pogoj ni izpolnjen') { if (-not $Condition) { throw $Message } }
function InModule([scriptblock]$Sb, [object[]]$ArgumentList = @()) { & $mod $Sb @ArgumentList }

Write-Host "`nKatalogi" -ForegroundColor Cyan
$validTypes = 'registry', 'service', 'task', 'command', 'feature', 'dns'
$validKinds = 'DWord', 'QWord', 'String', 'ExpandString', 'MultiString', 'Binary'
foreach ($kind in 'Tweaks', 'Apps', 'Debloat', 'Repairs') {
    Test-Case "$kind - JSON se naloži, ID-ji so unikatni, obvezna polja" {
        $items = @(Get-WFCatalog -Kind $kind)
        Assert ($items.Count -gt 0) 'Prazen katalog'
        $dupes = $items | Group-Object id | Where-Object Count -gt 1
        Assert (-not $dupes) ("Podvojeni ID-ji: " + (($dupes | ForEach-Object Name) -join ', '))
        foreach ($i in $items) { foreach ($f in 'id', 'name', 'category', 'description') { Assert ([bool]$i.$f) "$($i.id): manjka '$f'" } }
    }
}
Test-Case 'Prevodi - SL in EN imata enake ključe' {
    $j = Get-Content (Join-Path $root 'src\WinForge\Lang\strings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $sl = @($j.sl.PSObject.Properties.Name); $en = @($j.en.PSObject.Properties.Name)
    $diff = Compare-Object $sl $en
    Assert (-not $diff) ('Razlike: ' + (($diff | ForEach-Object { "$($_.InputObject)$($_.SideIndicator)" }) -join ', '))
}
Test-Case 'Katalogi - ime in opis v SL in EN, kategorija prevedena' {
    $j = Get-Content (Join-Path $root 'src\WinForge\Lang\strings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($kind in 'Tweaks', 'Apps', 'Debloat', 'Repairs') {
        foreach ($i in Get-WFCatalog -Kind $kind) {
            foreach ($f in 'name', 'description') { foreach ($l in 'sl', 'en') { Assert ([bool]$i.$f.$l) "$($i.id): manjka $f.$l" } }
            Assert ([bool]$j.sl.PSObject.Properties["cat.$($i.category)"]) "$($i.id): kategorija '$($i.category)' ni prevedena"
            if ($i.PSObject.Properties['risk']) { Assert ($i.risk -in 'low', 'medium', 'high') "$($i.id): neveljavno tveganje" }
        }
    }
}
Test-Case 'Aplikacije - vsaj en vir, veljavni in unikatni ID-ji' {
    $chocos = @(); $wingets = @()
    foreach ($a in Get-WFCatalog -Kind Apps) {
        $c = InModule { param($x) Get-WFPackageId $x 'choco' } @($a)
        $w = InModule { param($x) Get-WFPackageId $x 'winget' } @($a)
        $hp = $a.PSObject.Properties['homepage'] -and $a.homepage -match '^https://'
        Assert ([bool]$c -or [bool]$w -or $hp) "$($a.id): ni ne v winget ne v Chocolatey ne povezave"
        if ($c) { Assert ($c -cmatch '^[a-z0-9][a-z0-9.\-]*$') "$($a.id): neveljaven choco ID '$c'"; $chocos += $c }
        if ($w) { Assert ($w -match '^[\w.+\-]+$') "$($a.id): neveljaven winget ID '$w'"; $wingets += $w }
    }
    $d1 = @($chocos | Group-Object | Where-Object Count -gt 1); $d2 = @($wingets | Group-Object | Where-Object Count -gt 1)
    Assert ($d1.Count -eq 0) ('Podvojeni choco ID-ji: ' + (($d1 | ForEach-Object Name) -join ', '))
    Assert ($d2.Count -eq 0) ('Podvojeni winget ID-ji: ' + (($d2 | ForEach-Object Name) -join ', '))
}
Test-Case 'Predogled s Chocolatey uporabi choco ID in preskoči nameščene' {
    $plan = @(Get-WFPlan -Apps '7zip.7zip', 'Mozilla.Firefox' -PackageManager choco -AppStatus @{ '7zip.7zip' = 'Installed'; 'Mozilla.Firefox' = 'NotInstalled' })
    Assert ($plan.Count -eq 1) "Pričakovana 1 sprememba, dobljeno $($plan.Count)"
    Assert ($plan[0].PkgId -eq 'firefox' -and $plan[0].Manager -eq 'choco') "PkgId=$($plan[0].PkgId) Manager=$($plan[0].Manager)"
    $w = @(Get-WFPlan -Apps 'Mozilla.Firefox' -AppStatus @{ 'Mozilla.Firefox' = 'NotInstalled' })
    Assert ($w[0].PkgId -eq 'Mozilla.Firefox' -and $w[0].Manager -eq 'winget') 'winget predogled'
}
Test-Case 'Varnost - razveljavitev ne izbriše mape zunaj podatkovne mape' {
    InModule {
        if (Test-WFUnderDataRoot 'C:\Windows') { throw 'C:\Windows ne sme veljati za notranjo mapo' }
        if (Test-WFUnderDataRoot $script:DataRoot) { throw 'Sama podatkovna mapa ne sme biti izbrisljiva' }
        if (Test-WFUnderDataRoot ($script:DataRoot + '-evil\choco')) { throw 'Predpona imena ne sme zadostovati' }
        if (-not (Test-WFUnderDataRoot (Join-Path $script:DataRoot 'choco'))) { throw 'choco mora veljati za notranjo mapo' }
        if (Test-WFUnderDataRoot (Join-Path $script:DataRoot '..\Windows')) { throw '.. ne sme pobegniti iz mape' }
    }
}
Test-Case 'Različice - izbere najvišjo, ne zadnje objavljene' {
    InModule {
        if (-not ((ConvertTo-WFVersion '2.7.5') -gt (ConvertTo-WFVersion '1.4.8'))) { throw '2.7.5 > 1.4.8' }
        if (-not ((ConvertTo-WFVersion '1.10.0') -gt (ConvertTo-WFVersion '1.9.9'))) { throw '1.10 > 1.9' }
        if ((ConvertTo-WFVersion '3.10.91.91241028').Major -ne 3) { throw 'dolga različica' }
    }
}
Test-Case 'Aplikacije samo v Chocolatey (RustDesk) - winget jih preskoči, choco jih namesti' {
    $w = @(Get-WFPlan -Apps 'RustDesk.RustDesk' -AppStatus @{ 'RustDesk.RustDesk' = 'NotInWinget' })
    Assert ($w.Count -eq 0) 'winget ne sme planirati RustDeska'
    $c = @(Get-WFPlan -Apps 'RustDesk.RustDesk' -PackageManager choco -AppStatus @{ 'RustDesk.RustDesk' = 'NotInstalled' })
    Assert ($c.Count -eq 1 -and $c[0].PkgId -eq 'rustdesk') "choco: $($c[0].PkgId)"
    $u = InModule { Get-WFPackageId (Get-WFCatalog -Kind Apps | Where-Object id -eq 'Devolutions.UniGetUI') 'winget' }
    Assert ($u -eq 'Devolutions.UniGetUI') "UniGetUI: $u"
}
Test-Case 'Čista namestitev - izbor obstaja in privzeti pogled je Gumbi' {
    $ess = @(Get-WFCatalog -Kind Apps | Where-Object { $_.PSObject.Properties['essential'] -and $_.essential })
    Assert ($ess.Count -ge 10) "Premalo aplikacij za čisto namestitev: $($ess.Count)"
    foreach ($a in $ess) {
        $w = InModule { param($x) Get-WFPackageId $x 'winget' } @($a); $c = InModule { param($x) Get-WFPackageId $x 'choco' } @($a)
        Assert ([bool]$w -and [bool]$c) "$($a.id): izbor za čisto namestitev mora delovati z obema viroma"
    }
    $def = InModule { $p = Get-WFSettingsPath; $bak = $null; if (Test-Path $p) { $bak = Get-Content $p -Raw; Remove-Item $p }; try { (Get-WFSettings).view } finally { if ($bak) { Set-Content $p $bak -Encoding UTF8 } } }
    Assert ($def -eq 'tiles') "Privzeti pogled: $def"
}
Test-Case 'Posodobitve - razčlenjevanje winget upgrade in predogled posodobitve' {
    $lines = @(
        'Name                                                         Id                                Version                Available',
        '-------------------------------------------------------------------------------------------------------------------------------------',
        '7-Zip 26.00 (x64 edition)                                    7zip.7zip                         26.00.00.0             26.06',
        'AIMP                                                         AIMP.AIMP                         v4.60.2177, 24.02.2020 5.10.2418',
        'Speccy                                                       Piriform.Speccy                   < 1.34.84              1.34.84',
        'VeraCrypt                                                    IDRIX.VeraCrypt                   1.24-Update4           1.26.31',
        '4 upgrades available.')
    $u = InModule { param($l) ConvertFrom-WFWingetUpgrade -Lines $l -ByPackage @{ '7zip.7zip' = '7zip.7zip'; 'Piriform.Speccy' = 'Piriform.Speccy'; 'IDRIX.VeraCrypt' = 'IDRIX.VeraCrypt' } } @(, $lines)
    Assert ($u.Count -eq 3) "Število: $($u.Count)"
    Assert ($u['7zip.7zip'].Current -eq '26.00.00.0' -and $u['7zip.7zip'].Available -eq '26.06') '7-Zip'
    Assert ($u['Piriform.Speccy'].Current -eq '< 1.34.84') "Speccy: $($u['Piriform.Speccy'].Current)"
    Assert ($u['IDRIX.VeraCrypt'].Available -eq '1.26.31') 'VeraCrypt'
    $p = @(Get-WFPlan -Apps '7zip.7zip' -AppStatus @{ '7zip.7zip' = 'Update' } -AppUpdates $u)
    Assert ($p.Count -eq 1 -and $p[0].Upgrade -and $p[0].Change -match '26\.06') "Predogled: $($p[0].Change)"
    $s = InModule { $st = @{ 'a' = 'Installed'; 'b' = 'NotInWinget' }; Set-WFUpdateStatus $st @{ a = 1; b = 1 }; $st }
    Assert ($s.a -eq 'Update' -and $s.b -eq 'NotInWinget') 'Set-WFUpdateStatus'
}
Test-Case 'Jezik - preklop SL/EN spremeni izpis' {
    Set-WFLanguage en; $en = Get-WFString 'log.done' 1 2
    Set-WFLanguage sl; $sl = Get-WFString 'log.done' 1 2
    Assert ($en -eq 'Done: 1 succeeded, 2 failed.') "EN: $en"
    Assert ($sl -like 'Končano: 1*') "SL: $sl"
}
Test-Case 'Tweaki - vse akcije so veljavne' {
    foreach ($t in Get-WFCatalog -Kind Tweaks) {
        Assert (@($t.actions).Count -gt 0) "$($t.id): brez akcij"
        Assert ($t.risk -in 'low', 'medium', 'high') "$($t.id): neveljavno tveganje"
        foreach ($a in $t.actions) {
            Assert ($a.type -in $validTypes) "$($t.id): neznan tip $($a.type)"
            switch ($a.type) {
                'registry' {
                    Assert ($a.path -match '^(HKLM|HKCU|HKU):\\') "$($t.id): neveljavna pot $($a.path)"
                    Assert ($a.valueType -in $validKinds) "$($t.id): neveljaven valueType $($a.valueType)"
                    Assert ($null -ne $a.value) "$($t.id): manjka value"
                }
                'service' { Assert ($a.startup -in 'Automatic', 'AutomaticDelayed', 'Manual', 'Disabled') "$($t.id): neveljaven startup" }
                'task'    { Assert ($a.path -like '\*\') "$($t.id): pot opravila mora začeti in končati z \"; Assert ($a.state -in 'Enabled', 'Disabled') "$($t.id): neveljavno stanje" }
                'command' {
                    foreach ($k in 'test', 'apply', 'undo') {
                        Assert ([bool]$a.$k) "$($t.id): ukaz brez '$k'"
                        $errs = $null; [void][Management.Automation.PSParser]::Tokenize([string]$a.$k, [ref]$errs)
                        Assert (-not $errs) "$($t.id): sintaksna napaka v '$k'"
                    }
                }
                'feature' { Assert ([bool]$a.name -and $a.state -in 'Enabled', 'Disabled') "$($t.id): neveljavna funkcija" }
                'dns'     { foreach ($s in @($a.servers)) { Assert ([bool]([ipaddress]::TryParse($s, [ref]$null))) "$($t.id): neveljaven DNS $s" } }
            }
        }
    }
}
Test-Case 'Popravila - vsako ima skripto' {
    $keys = InModule { $script:RepairScripts.Keys }
    foreach ($r in Get-WFCatalog -Kind Repairs) { if ($r.PSObject.Properties['open']) { continue }; Assert ($keys -contains $r.id) "$($r.id): ni skripte" }
}
foreach ($pf in Get-ChildItem (Join-Path $root 'profiles') -Filter *.json) {
    Test-Case "Profil $($pf.Name) - vsi ID-ji obstajajo" {
        $p = Import-WFProfile $pf.FullName
        foreach ($pair in @(@('Tweaks', $p.Tweaks), @('Apps', $p.Apps), @('Debloat', $p.Debloat), @('Repairs', $p.Repairs))) {
            $ids = @(Get-WFCatalog -Kind $pair[0] | ForEach-Object id)
            foreach ($id in $pair[1]) { Assert ($ids -contains $id) "Neznan ID v profilu: $id" }
        }
    }
}
Test-Case 'Dnevnik - isti vnos se ob menjavi jezika izriše v novem jeziku' {
    InModule {
        $q = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
        $global:WFLogQueue = $q
        try {
            Set-WFLanguage sl
            $chg = Get-WFActionChangeRef ([pscustomobject]@{ type = 'registry'; path = 'HKCU:\X'; name = 'Y'; valueType = 'DWord'; value = 1 }) ([pscustomobject]@{ ValueExists = $false })
            Write-WFLog (tr 'log.change' (Get-WFItemRef Tweaks 'privacy.telemetry') $chg) Ok
            $e = $null; [void]$q.TryDequeue([ref]$e)
            $sl = Format-WFLogEntry $e
            Set-WFLanguage en
            $en = Format-WFLogEntry $e
            if ($sl -notmatch 'Zmanjšaj telemetrijo' -or $sl -notmatch 'zdaj: ni nastavljeno') { throw "SL: $sl" }
            if ($en -notmatch 'Reduce telemetry' -or $en -notmatch 'now: not set' -or $en -notmatch '\[ OK \]') { throw "EN: $en" }
        } finally { $global:WFLogQueue = $null; Set-WFLanguage sl }
    }
}
Test-Case 'Podpis - branding.json in manifest' {
    $b = InModule { Get-WFBranding }
    Assert ($b.signature.en -eq 'Made by Marko Kosednar' -and $b.role.en -eq 'System Engineer') "Podpis EN: $($b.signature.en) / $($b.role.en)"
    Assert ($b.signature.sl -eq 'Izdelal Marko Kosednar' -and $b.role.sl -eq 'Sistemski inženir') "Podpis SL: $($b.signature.sl) / $($b.role.sl)"
    $both = InModule { param($b) Set-WFLanguage sl; $s = Get-WFText $b.signature; Set-WFLanguage en; $e = Get-WFText $b.signature; Set-WFLanguage sl; @($s, $e) } @($b)
    Assert ($both[0] -ne $both[1]) 'Podpis se mora ob menjavi jezika spremeniti'
    Assert ($b.version -match '^\d+\.\d+\.\d+$') "Različica: $($b.version)"
    Assert ((Import-PowerShellDataFile (Join-Path $root 'src\WinForge\WinForge.psd1')).Author -eq 'Marko Kosednar') 'Author v manifestu'
    $lic = Join-Path $root 'LICENSE'
    Assert ((Test-Path $lic) -and ((Get-Content $lic -Raw) -match 'MIT License' -and (Get-Content $lic -Raw) -match 'Copyright \(c\) 2026 Marko Kosednar')) 'Licenca MIT'
    # install.ps1 se prenese z "irm" brez navedbe kodiranja: mora biti cisti ASCII in brez napak v sintaksi.
    $inst = [IO.File]::ReadAllBytes((Join-Path $root 'docs\install.ps1'))
    Assert (-not ($inst | Where-Object { $_ -gt 127 })) 'install.ps1 je cisti ASCII'
    $perr = $null; [void][Management.Automation.PSParser]::Tokenize([Text.Encoding]::ASCII.GetString($inst), [ref]$perr)
    Assert (@($perr).Count -eq 0) 'install.ps1 brez napak v sintaksi'
    # Predogled z eno samo spremembo: seznam se ne sme razpakirati (strogi nacin, .Count).
    $one = InModule { Set-StrictMode -Version 2.0; $p = @(Get-WFPlanResult @([pscustomobject]@{ Change = 'x' }, 'log')); $p.Count }
    Assert ($one -eq 1) "Get-WFPlanResult z eno spremembo: $one"
    # Filter brez prikazanih elementov: seznam kandidatov mora biti prazen (sicer se WinForge zapre).
    $empty = InModule { Set-StrictMode -Version 2.0; $script:Views = @{ Apps = @() }; $script:Page = 'Apps'; $c = @(Get-WFVisibleCandidates); $n = $c.Count; $null = @($c | Where-Object { -not $_.Selected }); $n }
    Assert ($empty -eq 0) "Get-WFVisibleCandidates pri praznem pogledu: $empty"
}

Write-Host "`nRegistry: uveljavi -> razveljavi" -ForegroundColor Cyan
$testKey = 'HKCU:\Software\WinForgeTest'
Remove-Item $testKey -Recurse -Force -ErrorAction SilentlyContinue

Test-Case 'Nova vrednost v novem ključu: razveljavitev odstrani vrednost in ključ' {
    InModule {
        $a = [pscustomobject]@{ type = 'registry'; path = 'HKCU:\Software\WinForgeTest\Sub'; name = 'Foo'; valueType = 'DWord'; value = 0 }
        $before = Get-WFActionState $a
        if ($before.KeyExists -or $before.ValueExists) { throw 'Testni ključ že obstaja' }
        if ((Test-WFActionApplied $a $before) -ne $false) { throw 'Ne bi smelo biti uveljavljeno' }
        Invoke-WFAction $a
        if (-not (Test-WFActionApplied $a (Get-WFActionState $a))) { throw 'Po uveljavitvi ni uveljavljeno' }
        # simuliraj shranjevanje v JSON (kot varnostna kopija)
        $b = $before | ConvertTo-Json | ConvertFrom-Json
        Restore-WFActionState $a $b
        if (Test-Path 'HKCU:\Software\WinForgeTest\Sub') { throw 'Prazen ključ ni bil odstranjen' }
    }
}
Test-Case 'Obstoječa vrednost: razveljavitev povrne staro vrednost in tip' {
    New-Item $testKey -Force | Out-Null
    New-ItemProperty $testKey -Name 'Bar' -Value 'staro' -PropertyType String | Out-Null
    InModule {
        $a = [pscustomobject]@{ type = 'registry'; path = 'HKCU:\Software\WinForgeTest'; name = 'Bar'; valueType = 'DWord'; value = 1 }
        $b = Get-WFActionState $a | ConvertTo-Json | ConvertFrom-Json
        Invoke-WFAction $a
        if ((Get-WFRegistryState $a.path $a.name).ValueType -ne 'DWord') { throw 'Tip ni DWord' }
        Restore-WFActionState $a $b
        $s = Get-WFRegistryState $a.path $a.name
        if ($s.ValueType -ne 'String' -or $s.Value -ne 'staro') { throw "Povrnjeno napačno: $($s.ValueType)=$($s.Value)" }
    }
}
Test-Case 'Privzeta vrednost (default) in prazen niz' {
    InModule {
        $a = [pscustomobject]@{ type = 'registry'; path = 'HKCU:\Software\WinForgeTest\Def'; name = '(default)'; valueType = 'String'; value = '' }
        $b = Get-WFActionState $a
        Invoke-WFAction $a
        if (-not (Test-WFActionApplied $a (Get-WFActionState $a))) { throw '(default) ni uveljavljen' }
        Restore-WFActionState $a $b
        if (Test-Path 'HKCU:\Software\WinForgeTest\Def') { throw 'Ključ ni bil odstranjen' }
    }
}
Test-Case 'DWord 0xFFFFFFFF in Binary/MultiString' {
    InModule {
        foreach ($a in @(
                [pscustomobject]@{ type = 'registry'; path = 'HKCU:\Software\WinForgeTest'; name = 'Big'; valueType = 'DWord'; value = 4294967295 },
                [pscustomobject]@{ type = 'registry'; path = 'HKCU:\Software\WinForgeTest'; name = 'Bin'; valueType = 'Binary'; value = @(1, 2, 255) },
                [pscustomobject]@{ type = 'registry'; path = 'HKCU:\Software\WinForgeTest'; name = 'Multi'; valueType = 'MultiString'; value = @('a', 'b') })) {
            Invoke-WFAction $a
            $s = Get-WFActionState $a | ConvertTo-Json | ConvertFrom-Json   # tudi po JSON
            if (-not (Test-WFActionApplied $a $s)) { throw "$($a.name) ni uveljavljen (prebrano: $($s.Value))" }
        }
    }
}
Remove-Item $testKey -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "`nBranje stanja (samo branje)" -ForegroundColor Cyan
Test-Case 'Get-WFTweakStatus vrne stanje za vse tweake' {
    $s = @(Get-WFTweakStatus)
    Assert ($s.Count -eq @(Get-WFCatalog -Kind Tweaks).Count) 'Manjkajo stanja'
    foreach ($x in $s) { Assert ($x.Status -in 'Applied', 'NotApplied', 'Partial', 'NotApplicable') "$($x.Id): $($x.Status)" }
}
Test-Case 'Get-WFPlan (tweaki) ne spremeni ničesar in vrne objekte' {
    $ids = @(Get-WFCatalog -Kind Tweaks | ForEach-Object id)
    $before = @(Get-WFTweakStatus | ForEach-Object { "$($_.Id)=$($_.Status)" }) -join ';'
    $plan = @(Get-WFPlan -Tweaks $ids)
    $after = @(Get-WFTweakStatus | ForEach-Object { "$($_.Id)=$($_.Status)" }) -join ';'
    Assert ($before -eq $after) 'Predogled je spremenil stanje!'
    foreach ($p in $plan) { Assert ([bool]$p.Change) 'Prazen opis spremembe' }
}
Test-Case 'Get-WFServiceState / Get-WFTaskState' {
    InModule {
        if (-not (Get-WFServiceState 'Winmgmt').Exists) { throw 'Winmgmt bi moral obstajati' }
        if ((Get-WFServiceState 'NeObstajaXYZ').Exists) { throw 'Neobstoječa storitev' }
        $null = Get-WFTaskState '\Microsoft\Windows\Application Experience\' 'Microsoft Compatibility Appraiser'
    }
}

Write-Host "`nProfili in GUI" -ForegroundColor Cyan
Test-Case 'Export/Import profila' {
    $tmp = Join-Path $env:TEMP "wf-test-$([guid]::NewGuid()).json"
    try {
        Export-WFProfile -Path $tmp -Name 'Test' -Tweaks 'ux.dark-mode' -Apps '7zip.7zip' -PackageManager choco
        $p = Import-WFProfile $tmp
        Assert ($p.Name -eq 'Test' -and $p.Tweaks -contains 'ux.dark-mode' -and $p.Apps -contains '7zip.7zip' -and $p.Debloat.Count -eq 0) 'Neujemanje'
        Assert ($p.PackageManager -eq 'choco') "PackageManager=$($p.PackageManager)"
        Assert ((Import-WFProfile (Join-Path $root 'profiles\priporoceno.json')).PackageManager -eq 'winget') 'Stari profil brez packageManager mora biti winget'
    } finally { Remove-Item $tmp -ErrorAction SilentlyContinue }
}
Test-Case 'XAML okna se razčleni in vsebuje vse kontrolnike' {
    if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') { Write-Host '         (preskočeno - ni STA)' -ForegroundColor DarkGray; return }
    Add-Type -AssemblyName PresentationFramework
    InModule {
        Initialize-WFItemType
        $x = Get-Content (Join-Path $script:ModuleRoot 'Gui\MainWindow.xaml') -Raw -Encoding UTF8
        $w = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml]$x)))
        foreach ($n in 'ItemList', 'TileList', 'HistoryList', 'DetailRows', 'LogBox', 'BtnApply', 'BtnPlan', 'BtnUndo', 'BtnVerify',
            'AdminText', 'SearchBox', 'LangSl', 'LangEn', 'ThemeDark', 'ThemeLight', 'ViewList', 'ViewTiles', 'CountApps', 'BadgeRepairs',
            'SrcWinget', 'SrcChoco', 'ChocoBanner', 'BtnInstallChoco', 'BtnPortableChoco', 'ChocoModeText', 'DetailCol',
            'FilterBar', 'StatusCombo', 'CatCombo', 'BtnDetailClose', 'SignatureCard', 'AboutOverlay', 'BtnAboutClose',
            'LogHeader', 'LogLastLine', 'ViewListText', 'RecText', 'ClearText', 'LoadText', 'SaveText') {
            if (-not $w.FindName($n)) { throw "Manjka kontrolnik $n" }
        }
        $script:CatalogById = @{}
        $col = New-WFGuiItems 'Tweaks'
        if ($col.Count -lt 1) { throw 'Ni elementov' }
    }
}

Write-Host ("`nRezultat: {0} uspešnih, {1} neuspešnih" -f $script:Pass, $script:Fail) -ForegroundColor $(if ($script:Fail) { 'Red' } else { 'Green' })
if ($script:Fail) { exit 1 }
