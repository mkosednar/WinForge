function Resolve-WFSelection {
    param([string]$Kind, [string[]]$Ids)
    if (-not $Ids) { return @() }
    $catalog = Get-WFCatalog -Kind $Kind
    foreach ($id in $Ids) {
        $item = $catalog | Where-Object id -eq $id | Select-Object -First 1
        if ($item) { $item } else { Write-WFLog (tr 'log.unknownItem' $Kind $id) Warn }
    }
}

function Get-WFPlan {
    <#
    .SYNOPSIS
    Izračuna, kaj bi se spremenilo, ne da bi karkoli spremenil (kot "terraform plan").
    .EXAMPLE
    Get-WFPlan -Tweaks privacy.telemetry,ux.file-extensions -Apps 7zip.7zip
    #>
    [CmdletBinding()]
    param(
        [string[]]$Tweaks, [string[]]$Apps, [string[]]$Debloat, [string[]]$Repairs,
        [hashtable]$AppStatus, [hashtable]$DebloatStatus, [hashtable]$AppUpdates,
        [ValidateSet('winget', 'choco')][string]$PackageManager = 'winget'
    )
    $build = Get-WFOSBuild
    # NameRef/ChangeRef sta prevodljiva sklica: dnevnik ju ob menjavi jezika izriše znova.
    $newItem = {
        param($Kind, $CatalogKind, $Entry, $ChangeRef, $Extra)
        $o = [ordered]@{
            Kind = $Kind; Id = $Entry.id; Name = (Get-WFItemName $Entry); NameRef = (Get-WFItemRef $CatalogKind $Entry.id)
            Change = (Resolve-WFTextArg $ChangeRef); ChangeRef = $ChangeRef; Action = $null; PkgId = $null; Manager = $null; Upgrade = $false
        }
        if ($Extra) { foreach ($k in $Extra.Keys) { $o[$k] = $Extra[$k] } }
        [pscustomobject]$o
    }

    foreach ($t in Resolve-WFSelection Tweaks $Tweaks) {
        if (-not (Test-WFApplicable $t $build)) {
            Write-WFLog (tr 'log.notApplicable' (Get-WFItemRef Tweaks $t.id) $build) Warn
            continue
        }
        foreach ($a in $t.actions) {
            $state = Get-WFActionState $a
            $r = Test-WFActionApplied $a $state
            if ($r -eq $false) { & $newItem 'Tweak' 'Tweaks' $t (Get-WFActionChangeRef $a $state) @{ Action = $a } }
        }
    }

    if ($Apps) {
        if ($null -eq $AppStatus) {
            if ($null -eq $AppUpdates) { $AppUpdates = Get-WFAppUpdates -PackageManager $PackageManager }
            $AppStatus = Get-WFAppStatus -PackageManager $PackageManager -Updates $AppUpdates
        }
        foreach ($a in Resolve-WFSelection Apps $Apps) {
            if ($null -eq $AppStatus) { break }
            $st = $AppStatus[$a.id]
            if ($st -eq 'WebOnly') { continue }
            if ($st -eq 'NotInChoco') { Write-WFLog (tr 'log.notInChoco' (Get-WFItemRef Apps $a.id)) Warn; continue }
            if ($st -eq 'NotInWinget' -or -not (Get-WFPackageId $a $PackageManager)) { Write-WFLog (tr 'log.notInWinget' (Get-WFItemRef Apps $a.id)) Warn; continue }
            if ($st -eq 'Update') {
                # Nameščeno, na voljo novejša različica -> posodobitev
                $pkg = Get-WFPackageId $a $PackageManager
                $u = if ($AppUpdates -and $AppUpdates.ContainsKey($a.id)) { $AppUpdates[$a.id] } else { $null }
                $cur = if ($u) { $u.Current } else { '?' }; $avl = if ($u) { $u.Available } else { '?' }
                $ref = New-WFTextRef $(if ($PackageManager -eq 'choco') { 'plan.upgradeChoco' } else { 'plan.upgrade' }) @($pkg, $cur, $avl)
                & $newItem 'App' 'Apps' $a $ref @{ PkgId = $pkg; Manager = $PackageManager; Upgrade = $true }
                continue
            }
            if ($st -ne 'Installed') {
                $pkg = Get-WFPackageId $a $PackageManager
                $ref = New-WFTextRef $(if ($PackageManager -eq 'choco') { 'plan.installChoco' } else { 'plan.install' }) @($pkg)
                & $newItem 'App' 'Apps' $a $ref @{ PkgId = $pkg; Manager = $PackageManager }
            }
        }
    }

    if ($Debloat) {
        if ($null -eq $DebloatStatus) { $DebloatStatus = Get-WFDebloatStatus }
        foreach ($d in Resolve-WFSelection Debloat $Debloat) {
            if ($DebloatStatus[$d.id] -eq 'Installed') { & $newItem 'Debloat' 'Debloat' $d (New-WFTextRef 'plan.removeAppx' @($d.id)) $null }
        }
    }

    foreach ($r in Resolve-WFSelection Repairs $Repairs) {
        if (Get-WFProp $r 'open' '') { continue }   # plošče se odprejo v GUI, niso del uveljavitve
        & $newItem 'Repair' 'Repairs' $r '@plan.repair' $null
    }
}

function Save-WFBackup {
    param([Parameter(Mandatory)]$Backup)
    $file = Join-Path (Get-WFDataPath 'backups') ("{0}.json" -f $Backup.id)
    $Backup | ConvertTo-Json -Depth 12 | Set-Content -Path $file -Encoding UTF8
}

function Invoke-WFApply {
    <#
    .SYNOPSIS
    Uveljavi izbrane elemente. Pred vsako spremembo zabeleži prejšnje stanje,
    zato je vse (razen odstranjenih Appx paketov) mogoče razveljaviti z Restore-WFBackup.
    .EXAMPLE
    Invoke-WFApply -Tweaks privacy.telemetry -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [string[]]$Tweaks, [string[]]$Apps, [string[]]$Debloat, [string[]]$Repairs,
        [hashtable]$AppStatus, [hashtable]$DebloatStatus, [hashtable]$AppUpdates,
        [ValidateSet('winget', 'choco')][string]$PackageManager = 'winget',
        [switch]$NoRestorePoint
    )
    $plan = @(Get-WFPlan -Tweaks $Tweaks -Apps $Apps -Debloat $Debloat -Repairs $Repairs -AppStatus $AppStatus -DebloatStatus $DebloatStatus -AppUpdates $AppUpdates -PackageManager $PackageManager)
    if ($plan.Count -eq 0) {
        Write-WFLog (tr 'log.noChanges') Ok
        return [pscustomobject]@{ BackupId = $null; Succeeded = 0; Failed = 0 }
    }
    if (-not $PSCmdlet.ShouldProcess(('{0} changes' -f $plan.Count), 'Apply')) {
        foreach ($p in $plan) { Write-WFLog (tr 'log.planLine' "@kind.$($p.Kind)" $p.NameRef $p.ChangeRef) }
        return
    }
    Assert-WFAdmin
    Protect-WFDataRoot

    if (-not $NoRestorePoint) { New-WFRestorePoint }

    # Namestitve in posodobitve potrebujejo prostor (npr. Adobe kopira datoteke v C:\Config.Msi).
    if (@($plan | Where-Object { $_.Kind -eq 'App' }).Count) {
        try {
            $sysDisk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f $env:SystemDrive) -ErrorAction Stop
            if ($sysDisk.FreeSpace -lt 5GB) { Write-WFLog (tr 'log.lowDisk' ('{0:N1}' -f ($sysDisk.FreeSpace / 1GB)) $env:SystemDrive) Warn }
        } catch { }
    }

    $backup = [pscustomobject]@{
        id       = (Get-Date -Format 'yyyyMMdd-HHmmss')
        created  = (Get-Date).ToString('s')
        computer = $env:COMPUTERNAME
        user     = $env:USERNAME
        build    = Get-WFOSBuild
        restored = $null
        entries  = New-Object System.Collections.ArrayList
    }
    $ok = 0; $fail = 0

    foreach ($p in $plan) {
        try {
            switch ($p.Kind) {
                'Tweak' {
                    # Stanje preberemo tik pred spremembo, da je kopija točna.
                    $before = Get-WFActionState $p.Action
                    [void]$backup.entries.Add([pscustomobject]@{ kind = 'action'; id = $p.Id; name = $p.Name; ref = $p.NameRef; action = $p.Action; before = $before })
                    Save-WFBackup $backup
                    Invoke-WFAction $p.Action
                    Write-WFLog (tr 'log.change' $p.NameRef $p.ChangeRef) Ok
                }
                'App' {
                    if ((Get-WFProp $p 'Upgrade' $false)) {
                        Write-WFLog (tr 'log.upgrading' $p.NameRef) Step
                        Update-WFApp -Id $p.PkgId -Manager $p.Manager
                        [void]$backup.entries.Add([pscustomobject]@{ kind = 'upgrade'; id = $p.PkgId; name = $p.Name; ref = $p.NameRef; manager = $p.Manager }); Save-WFBackup $backup
                        Write-WFLog (tr 'log.upgraded' $p.NameRef) Ok
                        break
                    }
                    Write-WFLog (tr 'log.installing' $p.NameRef) Step
                    Install-WFApp -Id $p.PkgId -Manager $p.Manager
                    [void]$backup.entries.Add([pscustomobject]@{ kind = 'app'; id = $p.PkgId; name = $p.Name; ref = $p.NameRef; manager = $p.Manager }); Save-WFBackup $backup
                    Write-WFLog (tr 'log.installed' $p.NameRef) Ok
                }
                'Debloat' {
                    Write-WFLog (tr 'log.removing' $p.NameRef) Step
                    if (Remove-WFAppx $p.Id) {
                        [void]$backup.entries.Add([pscustomobject]@{ kind = 'appx'; id = $p.Id; name = $p.Name; ref = $p.NameRef }); Save-WFBackup $backup
                        Write-WFLog (tr 'log.removed' $p.NameRef) Ok
                    } else { Write-WFLog (tr 'log.notFound' $p.NameRef) }
                }
                'Repair' {
                    Write-WFLog (tr 'log.repairing' $p.NameRef) Step
                    Invoke-WFRepair $p.Id
                    Write-WFLog (tr 'log.repairDone' $p.NameRef) Ok
                }
            }
            $ok++
        } catch {
            $fail++
            Write-WFLog (tr 'log.change' $p.NameRef $_.Exception.Message) Error
            if ($p.Kind -eq 'App') { Write-WFLog (tr 'log.appFailHint') Warn }
        }
    }
    if ($backup.entries.Count -gt 0) {
        Save-WFBackup $backup
        Write-WFLog (tr 'log.backupSaved' $backup.id)
    }
    if (@($plan | Where-Object { $_.Kind -eq 'Tweak' -and $_.Action.type -eq 'registry' -and $_.Action.path -like 'HKCU:*Explorer*' }).Count) {
        Write-WFLog (tr 'log.explorerNote')
    }
    Write-WFLog (tr 'log.done' $ok $fail) $(if ($fail) { 'Warn' } else { 'Ok' })
    [pscustomobject]@{ BackupId = $(if ($backup.entries.Count) { $backup.id } else { $null }); Succeeded = $ok; Failed = $fail }
}

function Get-WFBackup {
    <# .SYNOPSIS Seznam varnostnih kopij sprememb (najnovejše najprej). #>
    [CmdletBinding()]
    param([string]$Id)
    $dir = Get-WFDataPath 'backups'
    $files = Get-ChildItem -Path $dir -Filter '*.json' -ErrorAction SilentlyContinue | Sort-Object Name -Descending
    foreach ($f in $files) {
        if ($Id -and $f.BaseName -ne $Id) { continue }
        try { $b = Get-Content $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json } catch { continue }
        $entries = @($b.entries)
        # Sklic (ref) se izriše v trenutnem jeziku; starejše kopije imajo samo ime.
        $names = @($entries | ForEach-Object { $r = Get-WFProp $_ 'ref'; if ($r) { Resolve-WFTextArg $r } else { $_.name } } | Select-Object -Unique)
        [pscustomobject]@{
            Id       = $b.id
            Created  = ([datetime]$b.created).ToString('yyyy-MM-dd HH:mm')
            Changes  = $entries.Count
            Summary  = (($names | Select-Object -First 4) -join ', ') + $(if ($names.Count -gt 4) { " (+$($names.Count - 4))" } else { '' })
            Restored = $(if ($b.restored) { ([datetime]$b.restored).ToString('yyyy-MM-dd HH:mm') } else { '' })
            Path     = $f.FullName
        }
    }
}

function Restore-WFBackup {
    <#
    .SYNOPSIS
    Razveljavi spremembe iz varnostne kopije (v obratnem vrstnem redu).
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$Id)
    $file = Join-Path (Get-WFDataPath 'backups') "$Id.json"
    if (-not (Test-Path $file)) { throw (tr 'err.noBackup' $Id) }
    $b = Get-Content $file -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $PSCmdlet.ShouldProcess($Id, 'Undo')) { return }
    Assert-WFAdmin
    Protect-WFDataRoot
    Write-WFLog (tr 'log.undoing' $Id) Step
    $entries = @($b.entries); [array]::Reverse($entries)
    $ok = 0; $fail = 0
    foreach ($e in $entries) {
        $nm = Get-WFProp $e 'ref' $e.name
        try {
            switch ($e.kind) {
                'action' { Restore-WFActionState -Action $e.action -Before $e.before; Write-WFLog (tr 'log.restored' $nm) Ok }
                'app'    { Write-WFLog (tr 'log.removing' $nm) Step; Uninstall-WFApp -Id $e.id -Manager (Get-WFProp $e 'manager' 'winget'); Write-WFLog (tr 'log.removed' $nm) Ok }
                'appx'   { Write-WFLog (tr 'log.appxNoRestore' $nm) Warn }
                'upgrade' { Write-WFLog (tr 'log.upgradeNoRestore' $nm) Warn }
                'folder' {
                    # Brišemo samo mape znotraj %ProgramData%\WinForge - ponarejena varnostna kopija ne sme izbrisati drugega.
                    if (-not (Test-WFUnderDataRoot $e.id)) { throw (tr 'err.folderOutside' $e.id) }
                    if (Test-Path -LiteralPath $e.id) { Remove-Item -LiteralPath $e.id -Recurse -Force }
                    Write-WFLog (tr 'log.folderRemoved' $e.id) Ok
                }
            }
            if ($e.kind -notin 'appx', 'upgrade') { $ok++ }
        } catch {
            $fail++
            Write-WFLog (tr 'log.change' $nm $_.Exception.Message) Error
        }
    }
    $b.restored = (Get-Date).ToString('s')
    $b | ConvertTo-Json -Depth 12 | Set-Content -Path $file -Encoding UTF8
    Write-WFLog (tr 'log.undoDone' $ok $fail) $(if ($fail) { 'Warn' } else { 'Ok' })
}
