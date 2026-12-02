<#
.SYNOPSIS
Returns the user-facing release notes for a tag from CHANGELOG.md (section "## vX.Y.Z").
Used by the release workflows for the GitHub and GitLab release descriptions.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Tag, [string]$Path = (Join-Path (Split-Path $PSScriptRoot -Parent) 'CHANGELOG.md'))
$lines = Get-Content -Path $Path -Encoding UTF8
$out = New-Object System.Collections.Generic.List[string]
$in = $false
foreach ($l in $lines) {
    if ($l -match '^##\s+(v[\w.\-]+)') { if ($in) { break }; $in = ($Matches[1] -eq $Tag); continue }
    if ($in) { $out.Add($l) }
}
$text = ($out -join "`n").Trim()
if (-not $text) { $text = "WinForge $Tag" }
$text
