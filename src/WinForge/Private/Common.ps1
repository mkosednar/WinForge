$script:ModuleRoot   = Split-Path $PSScriptRoot -Parent
$script:DataRoot     = Join-Path $env:ProgramData 'WinForge'
$script:CatalogCache = @{}
$script:Strings      = $null
$script:Lang         = 'sl'
$script:LastTr       = $null

#region Jezik / Language
function Initialize-WFStrings {
    if ($script:Strings) { return }
    $json = Get-Content (Join-Path $script:ModuleRoot 'Lang\strings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:Strings = @{}
    foreach ($lang in $json.PSObject.Properties) {
        $h = @{}
        foreach ($p in $lang.Value.PSObject.Properties) { $h[$p.Name] = $p.Value }
        $script:Strings[$lang.Name] = $h
    }
}

function Get-WFString {
    <#
    .SYNOPSIS
    Vrne preveden niz za trenutni jezik (z -f formatiranjem).
    Argumenti so lahko sklici, ki se prevedejo ob vsakem izrisu (tudi pozneje, ob menjavi jezika):
      @kind.Tweak               - drug ključ prevoda
      @item:Tweaks:<id>         - ime elementa kataloga
      @tr:<base64 json>         - ključ z argumenti (New-WFTextRef)
    #>
    param(
        [Parameter(Mandatory, Position = 0)][string]$Key,
        [Parameter(Position = 1, ValueFromRemainingArguments = $true)][object[]]$FormatArgs,
        [object[]]$ArgList
    )
    Initialize-WFStrings
    $s = $script:Strings[$script:Lang][$Key]
    if ($null -eq $s) { $s = $script:Strings['en'][$Key] }
    if ($null -eq $s) { $s = $Key }
    $raw = @()
    if ($PSBoundParameters.ContainsKey('ArgList')) { $raw = @($ArgList) } elseif ($FormatArgs) { $raw = @($FormatArgs) }
    $text = if ($raw.Count) { $s -f @($raw | ForEach-Object { Resolve-WFTextArg $_ }) } else { $s }
    # Zadnji klic si zapomnimo: Write-WFLog tako shrani ključ in argumente, ne le besedila.
    $script:LastTr = @{ Key = $Key; Args = $raw; Text = $text }
    $text
}
Set-Alias -Name tr -Value Get-WFString

function Get-WFRawString {
    <# Hiter prevod ključa brez argumentov in brez zapisa za dnevnik (za izris stotin elementov). #>
    param([string]$Key)
    if (-not $script:Strings) { Initialize-WFStrings }
    $s = $script:Strings[$script:Lang][$Key]
    if ($null -eq $s) { $s = $script:Strings['en'][$Key] }
    if ($null -eq $s) { $Key } else { $s }
}

function Resolve-WFTextArg {
    param($Value)
    if ($Value -isnot [string] -or -not $Value.StartsWith('@')) { return $Value }
    if ($Value -match '^@item:(\w+):(.+)$') {
        $kind = $Matches[1]; $id = $Matches[2]
        $item = $null
        try { $item = Get-WFCatalog -Kind $kind | Where-Object id -eq $id | Select-Object -First 1 } catch { }
        if ($item) { return (Get-WFItemName $item) } else { return $id }
    }
    if ($Value.StartsWith('@tr:')) {
        try {
            $j = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Value.Substring(4))) | ConvertFrom-Json
            return (Get-WFString -Key $j.k -ArgList @($j.a))
        } catch { return $Value }
    }
    $key = $Value.Substring(1)
    Initialize-WFStrings
    if ($script:Strings['en'].ContainsKey($key)) { return (Get-WFString $key) }
    $Value
}

function New-WFTextRef {
    <# Prevodljivo besedilo kot niz (@tr:...), ki ga lahko podamo kot argument ali shranimo. #>
    param([Parameter(Mandatory)][string]$Key, [object[]]$FormatArgs = @())
    $json = @{ k = $Key; a = @($FormatArgs | ForEach-Object { [string]$_ }) } | ConvertTo-Json -Compress
    '@tr:' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json))
}

function Get-WFItemRef { param([string]$Kind, [string]$Id) "@item:${Kind}:$Id" }

function Format-WFLogEntry {
    <# Izriše vnos dnevnika v TRENUTNEM jeziku (ključ + argumenti), sicer shranjeno besedilo. #>
    param([Parameter(Mandatory)]$Entry)
    $prefix = switch ($Entry.Level) {
        'Ok'    { Get-WFString 'lvl.ok' }
        'Warn'  { Get-WFString 'lvl.warn' }
        'Error' { Get-WFString 'lvl.error' }
        'Step'  { '==>' }
        default { '   ' }
    }
    $text = if ($Entry.Key) { Get-WFString -Key $Entry.Key -ArgList @($Entry.Args) } else { $Entry.Text }
    '{0} {1} {2}' -f $Entry.Time, $prefix, $text
}

function Get-WFUiStrings {
    Initialize-WFStrings
    $script:Strings[$script:Lang]
}

function Set-WFLanguage {
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('sl', 'en')][string]$Language)
    $script:Lang = $Language
}

function Get-WFLanguage { $script:Lang }

function Get-WFText {
    <# Lokaliziran tekst iz kataloga: niz ali objekt {"sl": "...", "en": "..."}. #>
    param($Value)
    if ($null -eq $Value) { return '' }
    if ($Value -is [string]) { return $Value }
    foreach ($l in @($script:Lang, 'en', 'sl')) {
        $p = $Value.PSObject.Properties[$l]
        if ($p -and $p.Value) { return [string]$p.Value }
    }
    ''
}
#endregion

function Get-WFBranding {
    <# Podpis avtorja (branding.json) in različica modula. #>
    $b = [ordered]@{ signature = ''; role = ''; author = ''; year = (Get-Date).Year; version = '' }
    try {
        $j = Get-Content (Join-Path $script:ModuleRoot 'branding.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($k in 'signature', 'role', 'author', 'year') { if ($j.PSObject.Properties[$k]) { $b[$k] = $j.$k } }
    } catch { }
    try { $b.version = (Import-PowerShellDataFile (Join-Path $script:ModuleRoot 'WinForge.psd1')).ModuleVersion } catch { }
    [pscustomobject]$b
}

#region Nastavitve uporabnika
function Get-WFSettingsPath { Join-Path $env:APPDATA 'WinForge\settings.json' }

function Get-WFSettings {
    $defaults = @{ lang = $(if ((Get-UICulture).Name -like 'sl*') { 'sl' } else { 'en' }); theme = 'dark'; view = 'tiles'; maximized = 'true'; source = 'winget' }
    $path = Get-WFSettingsPath
    if (Test-Path $path) {
        try {
            $j = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($k in @($defaults.Keys)) { if ($j.PSObject.Properties[$k] -and $j.$k) { $defaults[$k] = [string]$j.$k } }
        } catch { }
    }
    $defaults
}

function Save-WFSettings {
    param([hashtable]$Settings)
    $path = Get-WFSettingsPath
    $dir = Split-Path $path
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $Settings | ConvertTo-Json | Set-Content -Path $path -Encoding UTF8
}
#endregion

function Get-WFDataPath {
    param([string]$Child)
    $p = if ($Child) { Join-Path $script:DataRoot $Child } else { $script:DataRoot }
    # Zaklenjene mape (Protect-WFFolder) navaden uporabnik ne more ustvariti - takrat samo vrnemo pot.
    if (-not (Test-Path $p)) { try { New-Item -ItemType Directory -Path $p -Force -ErrorAction Stop | Out-Null } catch { } }
    $p
}

function Write-WFLog {
    param(
        [Parameter(Position = 0)][AllowEmptyString()][string]$Message,
        [Parameter(Position = 1)][ValidateSet('Info', 'Ok', 'Warn', 'Error', 'Step')][string]$Level = 'Info'
    )
    # Če je sporočilo prav rezultat zadnjega tr(), shranimo ključ in argumente - tako se ob menjavi jezika prevede.
    $last = $script:LastTr
    $script:LastTr = $null
    $entry = [pscustomobject]@{ Time = (Get-Date -Format 'HH:mm:ss'); Level = $Level; Text = $Message; Key = $null; Args = @() }
    if ($last -and $last.Text -ceq $Message) { $entry.Key = $last.Key; $entry.Args = @($last.Args) }
    $line = Format-WFLogEntry $entry
    # Dnevnik v %ProgramData%\WinForge\logs; ta mapa je po skrbniškem zagonu zaklenjena (samo branje za
    # uporabnike), zato brez skrbniških pravic pišemo v %LOCALAPPDATA%\WinForge\logs - brez napak v dnevniku.
    # Testi (WINFORGE_NOLOG=1) ne pišejo v pravi dnevnik uporabnika.
    if ($env:WINFORGE_NOLOG -ne '1') {
        $logName = '{0:yyyy-MM-dd}.log' -f (Get-Date)
        try {
            Add-Content -Path (Join-Path (Get-WFDataPath 'logs') $logName) -Value $line -Encoding UTF8 -ErrorAction Stop
        } catch {
            try {
                $alt = Join-Path $env:LOCALAPPDATA 'WinForge\logs'
                if (-not (Test-Path $alt)) { New-Item -ItemType Directory -Path $alt -Force -ErrorAction Stop | Out-Null }
                Add-Content -Path (Join-Path $alt $logName) -Value $line -Encoding UTF8 -ErrorAction Stop
            } catch { }
        }
    }
    $queue = Get-Variable -Name WFLogQueue -Scope Global -ValueOnly -ErrorAction SilentlyContinue
    if ($null -ne $queue) {
        $queue.Enqueue($entry)
    } else {
        $color = switch ($Level) { 'Ok' { 'Green' } 'Warn' { 'Yellow' } 'Error' { 'Red' } 'Step' { 'Cyan' } default { 'Gray' } }
        Write-Host $line -ForegroundColor $color
    }
}

function Get-WFProp {
    param($Object, [string]$Name, $Default = $null)
    if ($null -ne $Object -and $Object.PSObject.Properties[$Name]) { $Object.$Name } else { $Default }
}

function Test-WFAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Assert-WFAdmin {
    if (-not (Test-WFAdmin)) { throw (tr 'err.admin') }
}

function Protect-WFFolder {
    <#
    Zaklene mapo: SYSTEM in Administratorji polni dostop, Uporabniki samo branje, brez dedovanja.
    Privzeti ACL za C:\ProgramData dovoljuje vsem uporabnikom ustvarjanje datotek v podmapah;
    ker WinForge iz te mape bere varnostne kopije in zaganja choco.exe s skrbniškimi pravicami,
    bi to omogočilo podtikanje datotek (npr. DLL) in dvig pravic.
    #>
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) { New-Item -ItemType Directory -Path $Path -Force | Out-Null }
    $inherit = [Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    $prop = [Security.AccessControl.PropagationFlags]::None
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($rule in @(@('S-1-5-18', 'FullControl'), @('S-1-5-32-544', 'FullControl'), @('S-1-5-32-545', 'ReadAndExecute'))) {
        $sid = New-Object Security.Principal.SecurityIdentifier $rule[0]
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($sid, $rule[1], $inherit, $prop, 'Allow')))
    }
    $acl.SetOwner((New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-544'))
    # -ErrorAction Stop: Set-Acl sicer ob napaki ne prekine izvajanja in mapa bi tiho ostala odklenjena.
    Set-Acl -LiteralPath $Path -AclObject $acl -ErrorAction Stop
}

function Protect-WFDataRoot {
    <# Ob skrbniškem zagonu zaklene %ProgramData%\WinForge (glej Protect-WFFolder). #>
    if (-not (Test-WFAdmin)) { return }
    try { Protect-WFFolder $script:DataRoot } catch { Write-WFLog ('ACL: {0}' -f $_.Exception.Message) Warn }
}

function Test-WFUnderDataRoot {
    param([string]$Path)
    if (-not $Path) { return $false }
    $full = [IO.Path]::GetFullPath($Path).TrimEnd('\') + '\'
    $root = [IO.Path]::GetFullPath($script:DataRoot).TrimEnd('\') + '\'
    $full.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -and $full -ne $root
}

function Get-WFOSBuild {
    [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber
}

function Test-WFApplicable {
    param($Item, [int]$Build = (Get-WFOSBuild))
    $min = Get-WFProp $Item 'minBuild'; $max = Get-WFProp $Item 'maxBuild'
    if ($min -and $Build -lt [int]$min) { return $false }
    if ($max -and $Build -gt [int]$max) { return $false }
    $true
}

function Get-WFCatalog {
    <#
    .SYNOPSIS
    Vrne elemente kataloga (Tweaks, Apps, Debloat, Repairs). Polja name/description so {sl, en}.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('Tweaks', 'Apps', 'Debloat', 'Repairs')][string]$Kind)
    if (-not $script:CatalogCache.ContainsKey($Kind)) {
        $file = Join-Path $script:ModuleRoot ("Catalog\{0}.json" -f $Kind.ToLower())
        $json = Get-Content -Path $file -Raw -Encoding UTF8 | ConvertFrom-Json
        $script:CatalogCache[$Kind] = @($json.items)
    }
    $script:CatalogCache[$Kind]
}

function Get-WFItemName { param($Item) Get-WFText $Item.name }

function Invoke-WFNative {
    <# Zažene zunanji program, izhod pošlje v dnevnik in preveri izhodno kodo. #>
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [string[]]$ArgumentList = @(),
        [Text.Encoding]$Encoding = [Text.Encoding]::UTF8,
        [int[]]$OkExitCodes = @(0),
        [switch]$Quiet,
        [switch]$PassThru
    )
    $prev = $null
    try { $prev = [Console]::OutputEncoding; [Console]::OutputEncoding = $Encoding } catch { }
    $code = 0
    $captured = New-Object System.Collections.Generic.List[string]
    try {
        & $FilePath @ArgumentList 2>&1 | ForEach-Object {
            $raw = ($_.ToString() -replace "`0", '')
            if ($PassThru) { foreach ($r in ($raw -split "`r?`n")) { $captured.Add($r) } }
            if ($Quiet) { return }
            $l = ($raw -split "`r" | Where-Object { $_.Trim() } | Select-Object -Last 1)
            if ($l -and $l -match '[\p{L}\p{N}]' -and $l -notmatch '[█▒]') { Write-WFLog $l.TrimEnd() }
        }
        $code = $LASTEXITCODE
    } finally {
        if ($prev) { try { [Console]::OutputEncoding = $prev } catch { } }
    }
    if ($OkExitCodes -notcontains $code) { throw (tr 'err.exitCode' (Split-Path $FilePath -Leaf) $code $code) }
    if ($PassThru) { return , $captured.ToArray() }
    $code
}
