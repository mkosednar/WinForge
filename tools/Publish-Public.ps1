<#
.SYNOPSIS
Publishes WinForge from the private development repository to the public repository and to GitLab.

The public repository only contains the code: one commit per release ("WinForge vX.Y.Z") and, between
releases, an "Update" commit (e.g. website changes). Workflows (.github) are not published.

Modes:
  release  - snapshot of the current commit as "WinForge <Tag>", tag, GitHub release with -Files, GitLab.
  update   - snapshot of the current commit as "Update" (no release), GitLab.
  init     - rebuilds the public history from all v* tags (one commit per tag) plus the current commit,
             copies the release files from the development repository, GitLab (force).

Environment: PUBLIC_REPO_TOKEN (contents: read/write on the public repository), DEV_TOKEN (read access to
the development repository, e.g. the workflow's GITHUB_TOKEN), GITLAB_TOKEN (optional).
#>
[CmdletBinding()]
param(
    [ValidateSet('release', 'update', 'init')][string]$Mode = 'update',
    [string]$Tag,
    [string[]]$Files = @(),
    [string]$PublicRepo = 'mkosednar/WinForge',
    [string]$DevRepo = $env:GITHUB_REPOSITORY,
    [string]$GitLabProject = 'mkosednar/WinForge',
    [string]$PublicUrl                              # only for tests: a git URL/path instead of the GitHub repository
)
$ErrorActionPreference = 'Stop'
if (-not $env:PUBLIC_REPO_TOKEN) { throw 'PUBLIC_REPO_TOKEN is not set.' }
if ($Mode -eq 'release' -and -not $Tag) { throw 'release mode needs -Tag.' }

function Invoke-Git {
    # Prijavo za github.com nastavi tudi actions/checkout; za javni repozitorij velja PUBLIC_REPO_TOKEN v naslovu.
    $out = & git -c 'http.https://github.com/.extraheader=' @args
    if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' ') failed ($LASTEXITCODE)" }
    $out
}
$pubUrl = if ($PublicUrl) { $PublicUrl } else { "https://x-access-token:$($env:PUBLIC_REPO_TOKEN)@github.com/$PublicRepo.git" }
$labUrl = if ($env:GITLAB_TOKEN) { "https://oauth2:$($env:GITLAB_TOKEN)@gitlab.com/$GitLabProject.git" } else { $null }
$env:GIT_AUTHOR_NAME = 'Marko Kosednar'; $env:GIT_AUTHOR_EMAIL = 'marko.kosednar+github.com@gmail.com'
$env:GIT_COMMITTER_NAME = $env:GIT_AUTHOR_NAME; $env:GIT_COMMITTER_EMAIL = $env:GIT_AUTHOR_EMAIL

# Snapshot of a commit without .github, as a child of $Parent. Returns $Parent when nothing changed.
function New-Snapshot([string]$Rev, [string]$Message, [string]$Parent, [switch]$Always) {
    $idx = Join-Path ([IO.Path]::GetTempPath()) ('wf-index-' + [guid]::NewGuid().ToString('N'))
    $env:GIT_INDEX_FILE = $idx
    try {
        Invoke-Git read-tree $Rev | Out-Null
        Invoke-Git rm -r -f --cached --quiet --ignore-unmatch .github | Out-Null
        $tree = ([string](Invoke-Git write-tree)).Trim()
    } finally {
        Remove-Item Env:GIT_INDEX_FILE -ErrorAction SilentlyContinue
        Remove-Item $idx -Force -ErrorAction SilentlyContinue
    }
    if (-not $Always -and $Parent -and ([string](Invoke-Git rev-parse "$Parent^{tree}")).Trim() -eq $tree) { return $Parent }
    $date = ([string](Invoke-Git log -1 --format=%cI $Rev)).Trim()
    $env:GIT_AUTHOR_DATE = $date; $env:GIT_COMMITTER_DATE = $date
    try {
        $a = @('commit-tree', $tree, '-m', $Message)
        if ($Parent) { $a += @('-p', $Parent) }
        ([string](Invoke-Git @a)).Trim()
    } finally { Remove-Item Env:GIT_AUTHOR_DATE, Env:GIT_COMMITTER_DATE -ErrorAction SilentlyContinue }
}

function Get-Notes([string]$T) {
    $f = Join-Path ([IO.Path]::GetTempPath()) "notes-$T.md"
    & (Join-Path $PSScriptRoot 'Get-ReleaseNotes.ps1') -Tag $T | Set-Content -Path $f -Encoding utf8
    $f
}

# GitHub release in the public repository (created, or files/notes replaced when it exists).
function Set-PublicRelease([string]$T, [string[]]$Assets, [bool]$Latest) {
    $env:GH_TOKEN = $env:PUBLIC_REPO_TOKEN
    $notes = Get-Notes $T
    & gh release view $T --repo $PublicRepo *> $null
    if ($LASTEXITCODE -eq 0) {
        if ($Assets) { & gh release upload $T @Assets --repo $PublicRepo --clobber; if ($LASTEXITCODE) { throw "upload $T failed" } }
        & gh release edit $T --repo $PublicRepo --notes-file $notes --title "WinForge $T"
    } else {
        & gh release create $T @Assets --repo $PublicRepo --title "WinForge $T" --notes-file $notes --verify-tag "--latest=$($Latest.ToString().ToLower())"
    }
    if ($LASTEXITCODE -ne 0) { throw "GitHub release $T failed ($LASTEXITCODE)" }
    Write-Host "Public release $T published."
}

function Publish-GitLab([string]$Main, [string[]]$Tags, [bool]$Force, [string[]]$DateRepos) {
    if (-not $labUrl) { Write-Host 'GITLAB_TOKEN is not set - GitLab skipped.'; return }
    $f = @(); if ($Force) { $f = @('--force') }
    $refs = @("${Main}:refs/heads/main") + @($Tags | ForEach-Object { "+refs/tags/${_}:refs/tags/$_" })
    Invoke-Git push @f $labUrl @refs | Out-Null
    foreach ($t in $Tags) {
        & (Join-Path $PSScriptRoot 'Publish-GitLabRelease.ps1') -Tag $t -Repository $PublicRepo -Project $GitLabProject -DateRepository $DateRepos
    }
}

# Current public main (none when the public repository is still empty)
$parent = $null
if ($Mode -ne 'init') {
    & git -c 'http.https://github.com/.extraheader=' fetch --quiet $pubUrl '+refs/heads/main:refs/public/main' 2>$null
    if ($LASTEXITCODE -eq 0) { $parent = ([string](Invoke-Git rev-parse refs/public/main)).Trim() }
}

switch ($Mode) {
    'init' {
        $tags = @(Invoke-Git tag -l 'v*') | Sort-Object { [version]($_.TrimStart('v')) }
        $map = [ordered]@{}
        foreach ($t in $tags) { $parent = New-Snapshot $t "WinForge $t" $parent -Always; $map[$t] = $parent }
        $main = New-Snapshot HEAD 'Update' $parent
        foreach ($t in $tags) { Invoke-Git tag -f $t $map[$t] | Out-Null }
        $refs = @("${main}:refs/heads/main") + @($tags | ForEach-Object { "refs/tags/${_}:refs/tags/$_" })
        Invoke-Git push --force $pubUrl @refs | Out-Null
        Write-Host "Public history rebuilt: $($tags.Count) releases + current state."
        $dl = Join-Path ([IO.Path]::GetTempPath()) 'wf-assets'
        for ($i = 0; $i -lt $tags.Count; $i++) {
            $t = $tags[$i]; $dir = Join-Path $dl $t
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            $env:GH_TOKEN = $env:DEV_TOKEN
            & gh release download $t --repo $DevRepo --dir $dir --clobber
            $assets = @(Get-ChildItem $dir -File | ForEach-Object FullName)
            Set-PublicRelease $t $assets ($i -eq $tags.Count - 1)
        }
        Publish-GitLab $main $tags $true @($DevRepo, $PublicRepo)
    }
    'release' {
        # Ponovni zagon iste izdaje ne doda nove spremembe.
        if ($parent -and ([string](Invoke-Git log -1 --format=%s $parent)).Trim() -eq "WinForge $Tag") { $c = $parent }
        else { $c = New-Snapshot HEAD "WinForge $Tag" $parent -Always }
        Invoke-Git tag -f $Tag $c | Out-Null
        Invoke-Git push $pubUrl "${c}:refs/heads/main" "+refs/tags/${Tag}:refs/tags/$Tag" | Out-Null
        Set-PublicRelease $Tag $Files $true
        Publish-GitLab $c @($Tag) $false @($PublicRepo)
    }
    'update' {
        $c = New-Snapshot HEAD 'Update' $parent
        if ($c -eq $parent) { Write-Host 'Public repository is already up to date.'; return }
        Invoke-Git push $pubUrl "${c}:refs/heads/main" | Out-Null
        Write-Host 'Public repository updated.'
        Publish-GitLab $c @() $false @()
    }
}
