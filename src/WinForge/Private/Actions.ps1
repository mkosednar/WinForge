# Osnovne akcije: registry, storitve, načrtovana opravila.
# Vsaka akcija ima: Get-State (trenutno stanje), Test (ali je že uveljavljena),
# Invoke (uveljavi) in Restore (vrne zabeleženo prejšnje stanje).

#region Registry
function ConvertTo-WFRegParts {
    param([Parameter(Mandatory)][string]$Path)
    if ($Path -notmatch '^(HKLM|HKCU|HKCR|HKU):\\(.+)$') { throw (tr 'err.regPath' $Path) }
    $hiveName = $Matches[1]
    $sub = $Matches[2].TrimEnd('\')
    $hive = switch ($hiveName) {
        'HKLM' { [Microsoft.Win32.RegistryHive]::LocalMachine }
        'HKCU' { [Microsoft.Win32.RegistryHive]::CurrentUser }
        'HKCR' { [Microsoft.Win32.RegistryHive]::ClassesRoot }
        'HKU'  { [Microsoft.Win32.RegistryHive]::Users }
    }
    [pscustomobject]@{ Hive = $hive; SubKey = $sub }
}

function Open-WFRegKey {
    param([Parameter(Mandatory)][string]$Path, [switch]$Writable, [switch]$Create)
    $parts = ConvertTo-WFRegParts $Path
    $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey($parts.Hive, [Microsoft.Win32.RegistryView]::Registry64)
    if ($Create) { return $base.CreateSubKey($parts.SubKey, $true) }
    $base.OpenSubKey($parts.SubKey, [bool]$Writable)
}

function Get-WFRegName([string]$Name) { if ($Name -eq '(default)') { '' } else { $Name } }

function Get-WFRegistryState {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][AllowEmptyString()][string]$Name)
    $n = Get-WFRegName $Name
    $key = Open-WFRegKey $Path
    if ($null -eq $key) {
        return [pscustomobject]@{ KeyExists = $false; ValueExists = $false; ValueType = $null; Value = $null }
    }
    try {
        if (@($key.GetValueNames()) -notcontains $n) {
            return [pscustomobject]@{ KeyExists = $true; ValueExists = $false; ValueType = $null; Value = $null }
        }
        $kind = $key.GetValueKind($n).ToString()
        $val = $key.GetValue($n, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        if ($val -is [byte[]]) { $val = [int[]]$val }
        [pscustomobject]@{ KeyExists = $true; ValueExists = $true; ValueType = $kind; Value = $val }
    } finally { $key.Close() }
}

function ConvertTo-WFRegValue {
    param([string]$ValueType, $Value)
    switch ($ValueType) {
        'DWord' {
            $n = [int64]$Value
            if ($n -gt [int]::MaxValue) { return [BitConverter]::ToInt32([BitConverter]::GetBytes([uint32]$n), 0) }
            return [int]$n
        }
        'QWord'       { return [int64]$Value }
        # Vejica prepreči, da bi PowerShell polje razvil v object[].
        'Binary'      { return , ([byte[]]@($Value)) }
        'MultiString' { return , ([string[]]@($Value)) }
        default       { return [string]$Value }
    }
}

function Set-WFRegistryValue {
    param([string]$Path, [AllowEmptyString()][string]$Name, [string]$ValueType, $Value)
    $key = Open-WFRegKey $Path -Create
    try {
        $kind = [Microsoft.Win32.RegistryValueKind]$ValueType
        $key.SetValue((Get-WFRegName $Name), (ConvertTo-WFRegValue $ValueType $Value), $kind)
    } finally { $key.Close() }
}

function Remove-WFRegistryValue {
    param([string]$Path, [AllowEmptyString()][string]$Name, [switch]$RemoveEmptyKey)
    $key = Open-WFRegKey $Path -Writable
    if ($null -eq $key) { return }
    $empty = $false
    try {
        $key.DeleteValue((Get-WFRegName $Name), $false)
        $empty = ($key.ValueCount -eq 0 -and $key.SubKeyCount -eq 0)
    } finally { $key.Close() }
    if ($RemoveEmptyKey -and $empty) {
        $parts = ConvertTo-WFRegParts $Path
        $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey($parts.Hive, [Microsoft.Win32.RegistryView]::Registry64)
        try { $base.DeleteSubKey($parts.SubKey, $false) } catch { }
    }
}

function Test-WFValueEqual {
    param($Current, $Desired, [string]$ValueType)
    if ($null -eq $Current) { return $false }
    switch ($ValueType) {
        'DWord' {
            # 0xFFFFFFFF je v PowerShellu int32 (-1), zato maska kot int64.
            $mask = [int64]4294967295
            return (([int64]$Current -band $mask) -eq ([int64]$Desired -band $mask))
        }
        'QWord' { return [int64]$Current -eq [int64]$Desired }
        { $_ -in 'Binary', 'MultiString' } { return (@($Current) -join '|') -eq (@($Desired) -join '|') }
        default { return [string]$Current -eq [string]$Desired }
    }
}
#endregion

#region Services
function Get-WFServiceState {
    param([Parameter(Mandatory)][string]$Name)
    $key = Open-WFRegKey "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
    if ($null -eq $key -or $null -eq $key.GetValue('Start')) {
        if ($key) { $key.Close() }
        return [pscustomobject]@{ Exists = $false; StartMode = $null }
    }
    try {
        $start = [int]$key.GetValue('Start')
        $delayed = [int]$key.GetValue('DelayedAutostart', 0)
    } finally { $key.Close() }
    $mode = switch ($start) {
        0 { 'Boot' } 1 { 'System' }
        2 { if ($delayed -eq 1) { 'AutomaticDelayed' } else { 'Automatic' } }
        3 { 'Manual' } 4 { 'Disabled' } default { 'Unknown' }
    }
    [pscustomobject]@{ Exists = $true; StartMode = $mode }
}

function Set-WFServiceStartup {
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$StartMode)
    $sc = switch ($StartMode) {
        'Automatic'        { 'auto' }
        'AutomaticDelayed' { 'delayed-auto' }
        'Manual'           { 'demand' }
        'Disabled'         { 'disabled' }
        default            { throw (tr 'err.startMode' $StartMode) }
    }
    $null = Invoke-WFNative -FilePath "$env:SystemRoot\System32\sc.exe" -ArgumentList @('config', $Name, 'start=', $sc) -Quiet
    if ($StartMode -eq 'Disabled') { Stop-Service -Name $Name -Force -ErrorAction SilentlyContinue }
}
#endregion

#region Scheduled tasks
function Get-WFTaskState {
    param([Parameter(Mandatory)][string]$TaskPath, [Parameter(Mandatory)][string]$TaskName)
    $t = Get-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction SilentlyContinue
    if (-not $t) { return [pscustomobject]@{ Exists = $false; State = $null } }
    [pscustomobject]@{ Exists = $true; State = $t.State.ToString() }
}

function Set-WFTaskState {
    param([string]$TaskPath, [string]$TaskName, [string]$State)
    if ($State -eq 'Disabled') { $null = Disable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop }
    else { $null = Enable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop }
}
#endregion

#region Command (preveri / uveljavi / razveljavi z ukazom)
# Ukazi so izključno iz kataloga (del podpisanega paketa), nikoli iz uporabniškega vnosa.
function Invoke-WFCatalogScript {
    param([Parameter(Mandatory)][string]$Script)
    & ([scriptblock]::Create($Script))
}

function Get-WFCommandState {
    param([Parameter(Mandatory)]$Action)
    $applied = $false
    try { $applied = [bool](Invoke-WFCatalogScript $Action.test | Select-Object -Last 1) } catch { $applied = $false }
    [pscustomobject]@{ Exists = $true; Applied = $applied }
}
#endregion

#region Windows optional features (Win32_OptionalFeature deluje tudi brez skrbniških pravic)
function Get-WFFeatureState {
    param([Parameter(Mandatory)][string]$Name)
    $f = $null
    try { $f = Get-CimInstance -ClassName Win32_OptionalFeature -Filter ("Name='{0}'" -f $Name.Replace("'", "''")) -ErrorAction Stop } catch { }
    if (-not $f) { return [pscustomobject]@{ Exists = $false; State = $null } }
    $state = switch ([int]$f.InstallState) { 1 { 'Enabled' } 2 { 'Disabled' } 3 { 'Absent' } default { 'Unknown' } }
    [pscustomobject]@{ Exists = $true; State = $state }
}

function Set-WFFeatureState {
    param([string]$Name, [string]$State)
    if ($State -eq 'Enabled') { $null = Enable-WindowsOptionalFeature -Online -FeatureName $Name -All -NoRestart -ErrorAction Stop }
    else { $null = Disable-WindowsOptionalFeature -Online -FeatureName $Name -NoRestart -ErrorAction Stop }
}
#endregion

#region DNS (aktivne fizične kartice; prejšnja ročna nastavitev ali DHCP se zabeleži za vsako kartico)
function Get-WFDnsAdapters {
    @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })
}

function Get-WFDnsState {
    $list = foreach ($a in Get-WFDnsAdapters) {
        $guid = $a.InterfaceGuid
        $ns = ''
        $k = Open-WFRegKey ("HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\{0}" -f $guid)
        if ($k) { try { $ns = [string]$k.GetValue('NameServer', '') } finally { $k.Close() } }
        [pscustomobject]@{ Index = $a.ifIndex; Alias = $a.Name; Guid = $guid; Servers = @($ns -split '[,\s]+' | Where-Object { $_ }) }
    }
    [pscustomobject]@{ Exists = (@($list).Count -gt 0); Adapters = @($list) }
}

function Set-WFDnsServers {
    param([string[]]$Servers)
    foreach ($a in Get-WFDnsAdapters) { Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses $Servers -ErrorAction Stop }
    Clear-DnsClientCache -ErrorAction SilentlyContinue
}

function Restore-WFDnsServers {
    param($Before)
    foreach ($b in @($Before.Adapters)) {
        $servers = @($b.Servers | Where-Object { $_ })
        if ($servers.Count) { Set-DnsClientServerAddress -InterfaceIndex $b.Index -ServerAddresses $servers -ErrorAction SilentlyContinue }
        else { Set-DnsClientServerAddress -InterfaceIndex $b.Index -ResetServerAddresses -ErrorAction SilentlyContinue }
    }
    Clear-DnsClientCache -ErrorAction SilentlyContinue
}
#endregion

#region Generic dispatch
function Get-WFActionState {
    param([Parameter(Mandatory)]$Action)
    switch ($Action.type) {
        'registry' { Get-WFRegistryState -Path $Action.path -Name $Action.name }
        'service'  { Get-WFServiceState -Name $Action.name }
        'task'     { Get-WFTaskState -TaskPath $Action.path -TaskName $Action.name }
        'command'  { Get-WFCommandState -Action $Action }
        'feature'  { Get-WFFeatureState -Name $Action.name }
        'dns'      { Get-WFDnsState }
        default    { throw (tr 'err.actionType' $Action.type) }
    }
}

function Test-WFActionApplied {
    <# $true = uveljavljeno, $false = ni, $null = ni relevantno na tem sistemu #>
    param([Parameter(Mandatory)]$Action, [Parameter(Mandatory)]$State)
    switch ($Action.type) {
        'registry' { return ($State.ValueExists -and (Test-WFValueEqual $State.Value $Action.value $Action.valueType)) }
        'service'  { if (-not $State.Exists) { return $null }; return ($State.StartMode -eq $Action.startup) }
        'task' {
            if (-not $State.Exists) { return $null }
            if ($Action.state -eq 'Disabled') { return ($State.State -eq 'Disabled') }
            return ($State.State -ne 'Disabled')
        }
        'command' { return [bool]$State.Applied }
        'feature' {
            if (-not $State.Exists) { return $null }
            if ($Action.state -eq 'Enabled') { return ($State.State -eq 'Enabled') }
            return ($State.State -ne 'Enabled')
        }
        'dns' {
            if (-not $State.Exists) { return $null }
            $want = (@($Action.servers) -join ',')
            foreach ($a in $State.Adapters) { if ((@($a.Servers) -join ',') -ne $want) { return $false } }
            return $true
        }
    }
}

function Invoke-WFAction {
    param([Parameter(Mandatory)]$Action)
    switch ($Action.type) {
        'registry' { Set-WFRegistryValue -Path $Action.path -Name $Action.name -ValueType $Action.valueType -Value $Action.value }
        'service'  { Set-WFServiceStartup -Name $Action.name -StartMode $Action.startup }
        'task'     { Set-WFTaskState -TaskPath $Action.path -TaskName $Action.name -State $Action.state }
        'command'  { $null = Invoke-WFCatalogScript $Action.apply }
        'feature'  { Set-WFFeatureState -Name $Action.name -State $Action.state }
        'dns'      { Set-WFDnsServers -Servers @($Action.servers) }
    }
}

function Restore-WFActionState {
    param([Parameter(Mandatory)]$Action, [Parameter(Mandatory)]$Before)
    switch ($Action.type) {
        'registry' {
            if ($Before.ValueExists) { Set-WFRegistryValue -Path $Action.path -Name $Action.name -ValueType $Before.ValueType -Value $Before.Value }
            else { Remove-WFRegistryValue -Path $Action.path -Name $Action.name -RemoveEmptyKey:(-not $Before.KeyExists) }
        }
        'service' {
            if ($Before.Exists -and $Before.StartMode -in 'Automatic', 'AutomaticDelayed', 'Manual', 'Disabled') {
                Set-WFServiceStartup -Name $Action.name -StartMode $Before.StartMode
                if ($Before.StartMode -like 'Automatic*') { Start-Service -Name $Action.name -ErrorAction SilentlyContinue }
            }
        }
        'task' {
            if ($Before.Exists) { Set-WFTaskState -TaskPath $Action.path -TaskName $Action.name -State $(if ($Before.State -eq 'Disabled') { 'Disabled' } else { 'Enabled' }) }
        }
        'command' { if (-not $Before.Applied -and $Action.undo) { $null = Invoke-WFCatalogScript $Action.undo } }
        'feature' {
            if ($Before.Exists -and $Before.State -in 'Enabled', 'Disabled') { Set-WFFeatureState -Name $Action.name -State $Before.State }
        }
        'dns' { Restore-WFDnsServers $Before }
    }
}

function Get-WFActionChangeRef {
    <# Opis spremembe kot prevodljiv sklic (@tr:...), da se v dnevniku prevede tudi ob menjavi jezika. #>
    param([Parameter(Mandatory)]$Action, $State)
    switch ($Action.type) {
        'registry' {
            $now = if ($State -and $State.ValueExists) { (@($State.Value) -join ',') } else { '@fmt.notSet' }
            New-WFTextRef 'fmt.regChange' @($Action.path, $Action.name, (@($Action.value) -join ','), $now)
        }
        'service' { New-WFTextRef 'fmt.service' @($Action.name, $(if ($State.Exists) { $State.StartMode } else { '-' }), $Action.startup) }
        'task'    { New-WFTextRef 'fmt.task' @($Action.path, $Action.name, $(if ($State.Exists) { $State.State } else { '-' }), $Action.state) }
        'command' { New-WFTextRef 'fmt.command' @((Get-WFActionTarget $Action)) }
        'feature' { New-WFTextRef 'fmt.feature' @($Action.name, $(if ($State.Exists) { $State.State } else { '-' }), $Action.state) }
        'dns'     { New-WFTextRef 'fmt.dns' @((@($State.Adapters | ForEach-Object { $_.Alias }) -join ', '), (Get-WFActionCurrent $Action $State), (@($Action.servers) -join ', ')) }
    }
}

function Format-WFActionChange {
    param([Parameter(Mandatory)]$Action, $State)
    Resolve-WFTextArg (Get-WFActionChangeRef $Action $State)
}

function Get-WFActionTarget {
    param([Parameter(Mandatory)]$Action)
    switch ($Action.type) {
        'registry' { '{0}\{1}' -f $Action.path, $Action.name }
        'service'  { $Action.name }
        'task'     { '{0}{1}' -f $Action.path, $Action.name }
        'command'  { if ($Action.PSObject.Properties['label']) { [string]$Action.label } else { ([string]$Action.apply).Trim() } }
        'feature'  { $Action.name }
        'dns'      { 'DNS' }
    }
}

function Get-WFActionDesired {
    param([Parameter(Mandatory)]$Action)
    switch ($Action.type) {
        'registry' { '{0} ({1})' -f (@($Action.value) -join ','), $Action.valueType }
        'service'  { $Action.startup }
        'task'     { $Action.state }
        'command'  { 'OK' }
        'feature'  { $Action.state }
        'dns'      { @($Action.servers) -join ', ' }
    }
}

function Get-WFActionCurrent {
    param([Parameter(Mandatory)]$Action, $State)
    switch ($Action.type) {
        'registry' { if ($State.ValueExists) { '{0} ({1})' -f (@($State.Value) -join ','), $State.ValueType } else { tr 'fmt.notSet' } }
        'service'  { if ($State.Exists) { $State.StartMode } else { '-' } }
        'task'     { if ($State.Exists) { $State.State } else { '-' } }
        'command'  { if ($State.Applied) { 'OK' } else { '-' } }
        'feature'  { if ($State.Exists) { $State.State } else { '-' } }
        'dns' {
            $vals = @($State.Adapters | ForEach-Object { if (@($_.Servers).Count) { @($_.Servers) -join ', ' } else { 'DHCP' } } | Select-Object -Unique)
            if ($vals.Count) { $vals -join ' / ' } else { '-' }
        }
    }
}
#endregion
