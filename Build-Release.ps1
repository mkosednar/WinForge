#Requires -Version 5.1
<#
.SYNOPSIS
Builds a release: dist\WinForge.zip (+ versioned copy) and SHA256 files; optionally Authenticode-signs the scripts.
Pripravi izdajo: dist\WinForge.zip (+ kopija z različico) in SHA256; po želji podpiše skripte.

.EXAMPLE
.\Build-Release.ps1
.\Build-Release.ps1 -CertificateThumbprint ABCD1234...   # sign with a certificate from Cert:\CurrentUser\My
#>
param([string]$CertificateThumbprint)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$version = (Import-PowerShellDataFile (Join-Path $root 'src\WinForge\WinForge.psd1')).ModuleVersion
$dist = Join-Path $root 'dist'
$stage = Join-Path $dist "WinForge-$version"

if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Path $stage -Force | Out-Null
foreach ($item in 'src', 'profiles', 'assets', 'Start-WinForge.ps1', 'Start-WinForge.cmd', 'README.md', 'README.sl.md', 'LICENSE') {
    $p = Join-Path $root $item
    if (Test-Path $p) { Copy-Item $p -Destination $stage -Recurse }
}

# Windows PowerShell 5.1 needs UTF-8 with BOM for non-ASCII characters in .ps1/.psm1/.psd1.
$utf8Bom = New-Object System.Text.UTF8Encoding($true)
Get-ChildItem $stage -Recurse -Include *.ps1, *.psm1, *.psd1 | ForEach-Object {
    $text = [IO.File]::ReadAllText($_.FullName)
    [IO.File]::WriteAllText($_.FullName, $text, $utf8Bom)
}

if ($CertificateThumbprint) {
    $cert = Get-Item "Cert:\CurrentUser\My\$CertificateThumbprint"
    Get-ChildItem $stage -Recurse -Include *.ps1, *.psm1, *.psd1 | ForEach-Object {
        $null = Set-AuthenticodeSignature -FilePath $_.FullName -Certificate $cert -TimestampServer 'http://timestamp.digicert.com'
    }
    Write-Host 'Scripts signed.' -ForegroundColor Green
}

# Stable name (releases/latest/download/WinForge.zip) + versioned copy
$zip = Join-Path $dist 'WinForge.zip'
$zipV = Join-Path $dist "WinForge-$version.zip"
foreach ($z in $zip, $zipV) { if (Test-Path $z) { Remove-Item $z -Force } }
# Standardne poti s '/' (Compress-Archive in ZipFile v .NET Framework uporabljata '\').
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$fsZip = [IO.File]::Open($zip, [IO.FileMode]::CreateNew)
$archive = New-Object IO.Compression.ZipArchive($fsZip, [IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($file in Get-ChildItem $stage -Recurse -File) {
        $entryName = $file.FullName.Substring($stage.Length + 1).Replace('\', '/')
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $file.FullName, $entryName, [IO.Compression.CompressionLevel]::Optimal)
    }
} finally { $archive.Dispose(); $fsZip.Dispose() }
Copy-Item $zip $zipV
$hash = (Get-FileHash $zip -Algorithm SHA256).Hash
"$hash  WinForge.zip" | Set-Content (Join-Path $dist 'WinForge.zip.sha256') -Encoding ASCII
"$hash  WinForge-$version.zip" | Set-Content (Join-Path $dist "WinForge-$version.zip.sha256") -Encoding ASCII

Write-Host "Release: $zip ($version)" -ForegroundColor Green
Write-Host "SHA256:  $hash"
