<#
.SYNOPSIS
Creates or updates the GitLab release for a WinForge tag, with links to the release files on GitHub.
Description: the tag's section in CHANGELOG.md. Release date: the GitHub release date, so GitLab
lists releases in version order.

Used by .github/workflows/release.yml (every new release) and gitlab-release.yml (manual, e.g. for older tags).
Needs the environment variable GITLAB_TOKEN (GitLab project access token with the "api" scope); without it the
script only prints a note and exits successfully, so the GitHub release is never blocked.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Tag,
    [string]$Ref,                                   # commit SHA, used only if the tag does not exist on GitLab yet
    [string]$Repository = 'mkosednar/WinForge',     # GitHub owner/name (release files are hosted there)
    [string]$Project = 'mkosednar/WinForge',        # GitLab project path
    [string]$GitLabUrl = 'https://gitlab.com',
    [string[]]$DateRepository = @()                # GitHub repositories to read the release date from (first match wins)
)
$ErrorActionPreference = 'Stop'
if (-not $env:GITLAB_TOKEN) { Write-Host 'GITLAB_TOKEN is not set - GitLab release skipped.'; return }

$api = '{0}/api/v4/projects/{1}' -f $GitLabUrl.TrimEnd('/'), [uri]::EscapeDataString($Project)
$headers = @{ 'PRIVATE-TOKEN' = $env:GITLAB_TOKEN }
$gh = "https://github.com/$Repository/releases/download/$Tag"
$ver = $Tag.TrimStart('v')
$links = @(
    @{ name = 'WinForge.zip'; url = "$gh/WinForge.zip"; link_type = 'package' }
    @{ name = 'WinForge.zip.sha256'; url = "$gh/WinForge.zip.sha256"; link_type = 'other' }
    @{ name = "WinForge-$ver.zip"; url = "$gh/WinForge-$ver.zip"; link_type = 'package' }
    @{ name = "WinForge-$ver.zip.sha256"; url = "$gh/WinForge-$ver.zip.sha256"; link_type = 'other' }
)
$notes = & (Join-Path $PSScriptRoot 'Get-ReleaseNotes.ps1') -Tag $Tag
$description = @"
$notes

---

**Zagon / Run** (Windows PowerShell):

``````powershell
irm https://kosednar.eu/winforge | iex
``````
"@
$body = @{ tag_name = $Tag; name = "WinForge $Tag"; description = $description; assets = @{ links = $links } }
if ($Ref) { $body.ref = $Ref }

# Datum izdaje z GitHuba: GitLab razvršča izdaje po released_at (sicer bi veljal trenutek ustvarjanja).
$releasedAt = $null
$ghHeaders = @{ 'User-Agent' = 'WinForge-release'; 'Accept' = 'application/vnd.github+json' }
if ($env:GITHUB_TOKEN) { $ghHeaders.Authorization = "Bearer $env:GITHUB_TOKEN" }
foreach ($r in @($DateRepository) + @($Repository)) {
    if (-not $r) { continue }
    try {
        $ghRel = Invoke-RestMethod -Uri "https://api.github.com/repos/$r/releases/tags/$([uri]::EscapeDataString($Tag))" -Headers $ghHeaders
        $releasedAt = ([datetime]$ghRel.published_at).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        break
    } catch { }
}
if (-not $releasedAt) { Write-Host "GitHub release date for $Tag not found - GitLab uses the current time." }
if ($releasedAt) { $body.released_at = $releasedAt }

try {
    $existing = Invoke-RestMethod -Method Get -Uri "$api/releases/$([uri]::EscapeDataString($Tag))" -Headers $headers
    # Obstoječa izdaja: posodobi opis (iz CHANGELOG.md) in datum izdaje (z GitHuba).
    $upd = @{ name = "WinForge $Tag"; description = $description }
    if ($releasedAt) { $upd.released_at = $releasedAt }
    Invoke-RestMethod -Method Put -Uri "$api/releases/$([uri]::EscapeDataString($Tag))" -Headers $headers -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes(($upd | ConvertTo-Json -Depth 4))) | Out-Null
    Write-Host "GitLab release $Tag updated (description$(if ($releasedAt) { ", date $releasedAt" }))."
    return
} catch {
    $code = $null; try { $code = [int]$_.Exception.Response.StatusCode } catch { }
    if ($code -ne 404) { throw "GitLab API error while checking release $Tag ($code): $($_.Exception.Message)" }
}
Invoke-RestMethod -Method Post -Uri "$api/releases" -Headers $headers -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Depth 6))) | Out-Null
Write-Host "GitLab release $Tag created: $GitLabUrl/$Project/-/releases/$Tag"
