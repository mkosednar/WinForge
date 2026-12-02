function Export-WFProfile {
    <#
    .SYNOPSIS
    Shrani izbor (tweaki, aplikacije, debloat, popravila, vir paketov) v JSON profil, primeren za Git.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$Name = 'Moj profil',
        [string[]]$Tweaks = @(), [string[]]$Apps = @(), [string[]]$Debloat = @(), [string[]]$Repairs = @(),
        [ValidateSet('winget', 'choco')][string]$PackageManager = 'winget'
    )
    [ordered]@{
        '$schema'      = 'winforge-profile/v1'
        name           = $Name
        created        = (Get-Date).ToString('s')
        packageManager = $PackageManager
        tweaks         = @($Tweaks)
        apps           = @($Apps)
        debloat        = @($Debloat)
        repairs        = @($Repairs)
    } | ConvertTo-Json -Depth 5 | Set-Content -Path $Path -Encoding UTF8
    Write-WFLog (tr 'log.profileSaved' $Path) Ok
}

function Import-WFProfile {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $p = Get-Content $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    $pm = [string](Get-WFProp $p 'packageManager' 'winget')
    if ($pm -notin 'winget', 'choco') { $pm = 'winget' }
    [pscustomobject]@{
        Name           = $p.name
        PackageManager = $pm
        Tweaks         = @($p.tweaks  | Where-Object { $_ })
        Apps           = @($p.apps    | Where-Object { $_ })
        Debloat        = @($p.debloat | Where-Object { $_ })
        Repairs        = @($p.repairs | Where-Object { $_ })
    }
}

function Invoke-WFProfile {
    <#
    .SYNOPSIS
    Uveljavi profil brez GUI-ja (za avtomatizacijo ali več računalnikov).
    .EXAMPLE
    Invoke-WFProfile -Path .\profiles\priporoceno.json -WhatIf
    .EXAMPLE
    Invoke-WFProfile -Path .\profiles\priporoceno.json -PackageManager choco
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$Path,
        [ValidateSet('winget', 'choco')][string]$PackageManager,
        [switch]$NoRestorePoint
    )
    $p = Import-WFProfile $Path
    $pm = if ($PackageManager) { $PackageManager } else { $p.PackageManager }
    Write-WFLog (tr 'log.profile' $p.Name) Step
    Invoke-WFApply -Tweaks $p.Tweaks -Apps $p.Apps -Debloat $p.Debloat -Repairs $p.Repairs -PackageManager $pm -NoRestorePoint:$NoRestorePoint -WhatIf:$WhatIfPreference
}
