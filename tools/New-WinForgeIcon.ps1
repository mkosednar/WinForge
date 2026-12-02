#Requires -Version 5.1
<#
.SYNOPSIS
Ustvari ikono WinForge (gradient + ključ, Segoe MDL2 Assets) kot .ico (16-256 px, PNG zapisi) in .png za splet.
.EXAMPLE
.\tools\New-WinForgeIcon.ps1
#>
param([string]$OutDir = (Join-Path (Split-Path $PSScriptRoot -Parent) 'assets'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }

function New-WfIconBitmap([int]$Size) {
    $bmp = New-Object System.Drawing.Bitmap $Size, $Size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'; $g.InterpolationMode = 'HighQualityBicubic'
    $g.Clear([System.Drawing.Color]::Transparent)
    $r = [single]($Size * 0.22)
    $rect = New-Object System.Drawing.RectangleF 0, 0, ($Size - 1), ($Size - 1)
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddArc($rect.X, $rect.Y, $r * 2, $r * 2, 180, 90)
    $path.AddArc($rect.Right - $r * 2, $rect.Y, $r * 2, $r * 2, 270, 90)
    $path.AddArc($rect.Right - $r * 2, $rect.Bottom - $r * 2, $r * 2, $r * 2, 0, 90)
    $path.AddArc($rect.X, $rect.Bottom - $r * 2, $r * 2, $r * 2, 90, 90)
    $path.CloseFigure()
    $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, ([System.Drawing.Color]::FromArgb(255, 0x5B, 0x8C, 0xFF)), ([System.Drawing.Color]::FromArgb(255, 0xA8, 0x55, 0xF7)), 45
    $g.FillPath($brush, $path)
    # Ključ (Segoe MDL2 Assets E90F), bel, sredinsko
    $font = New-Object System.Drawing.Font 'Segoe MDL2 Assets', ([single]($Size * 0.52)), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $fmt = New-Object System.Drawing.StringFormat
    $fmt.Alignment = 'Center'; $fmt.LineAlignment = 'Center'
    $g.DrawString([string][char]0xE90F, $font, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF 0, ([single]($Size * 0.02)), $Size, $Size), $fmt)
    $g.Dispose(); $font.Dispose(); $brush.Dispose(); $path.Dispose()
    $bmp
}

$sizes = 16, 24, 32, 48, 64, 128, 256
$pngs = foreach ($s in $sizes) {
    $b = New-WfIconBitmap $s
    $ms = New-Object System.IO.MemoryStream
    $b.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    if ($s -eq 256) { $b.Save((Join-Path $OutDir 'winforge.png'), [System.Drawing.Imaging.ImageFormat]::Png) }
    if ($s -eq 32) { $b.Save((Join-Path $OutDir 'favicon-32.png'), [System.Drawing.Imaging.ImageFormat]::Png) }
    $b.Dispose()
    , $ms.ToArray()
}

# ICO: glava + imenik + PNG zapisi (podprto od Windows Vista naprej)
$ico = Join-Path $OutDir 'winforge.ico'
$fs = [System.IO.File]::Create($ico)
$w = New-Object System.IO.BinaryWriter $fs
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $s = $sizes[$i]; $data = $pngs[$i]
    $w.Write([byte]$(if ($s -ge 256) { 0 } else { $s })); $w.Write([byte]$(if ($s -ge 256) { 0 } else { $s }))
    $w.Write([byte]0); $w.Write([byte]0); $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]$data.Length); $w.Write([uint32]$offset)
    $offset += $data.Length
}
foreach ($d in $pngs) { $w.Write($d) }
$w.Close(); $fs.Close()
Get-ChildItem $OutDir | Select-Object Name, Length
