param(
    [string]$AppUrl = "https://localhost"
)

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$DistDir = Join-Path $RepoRoot "dist"
$IconPng = Join-Path $RepoRoot "apps\mobile\web\icons\Icon-512.png"
$IconIco = Join-Path $DistDir "dream-music.ico"
$LauncherVbs = Join-Path $PSScriptRoot "launch-dream-desktop.vbs"

if (-not (Test-Path $DistDir)) {
    New-Item -ItemType Directory -Path $DistDir -Force | Out-Null
}

# Build a crisp 256x256 PNG-in-ICO Windows icon from Icon-512.png
if (Test-Path $IconPng) {
    Add-Type -AssemblyName System.Drawing
    $srcImg = [System.Drawing.Image]::FromFile($IconPng)
    try {
        $bmp = New-Object System.Drawing.Bitmap(256, 256)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.DrawImage($srcImg, 0, 0, 256, 256)
        $g.Dispose()

        $ms = New-Object System.IO.MemoryStream
        $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
        $pngBytes = $ms.ToArray()
        $ms.Dispose()
        $bmp.Dispose()

        $fs = [System.IO.File]::Create($IconIco)
        $bw = New-Object System.IO.BinaryWriter($fs)
        # ICONDIR header (6 bytes)
        $bw.Write([UInt16]0)        # Reserved
        $bw.Write([UInt16]1)        # Type: ICO
        $bw.Write([UInt16]1)        # Image count
        # ICONDIRENTRY (16 bytes)
        $bw.Write([Byte]0)          # Width: 0 means 256px
        $bw.Write([Byte]0)          # Height: 0 means 256px
        $bw.Write([Byte]0)          # Color palette
        $bw.Write([Byte]0)          # Reserved
        $bw.Write([UInt16]1)        # Color planes
        $bw.Write([UInt16]32)       # Bits per pixel
        $bw.Write([UInt32]$pngBytes.Length)
        $bw.Write([UInt32]22)       # Offset = 6 + 16
        # PNG payload
        $bw.Write($pngBytes)
        $bw.Close()
        $fs.Close()
    } finally {
        $srcImg.Dispose()
    }
}

$wscriptPath = Join-Path $env:WINDIR "System32\wscript.exe"
$wsh = New-Object -ComObject WScript.Shell

$desktopLnk = Join-Path ([Environment]::GetFolderPath("Desktop")) "Dream Music.lnk"
$startMenuDir = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
$startMenuLnk = Join-Path $startMenuDir "Dream Music.lnk"

foreach ($lnkPath in @($desktopLnk, $startMenuLnk)) {
    $shortcut = $wsh.CreateShortcut($lnkPath)
    $shortcut.TargetPath = $wscriptPath
    $shortcut.Arguments = "`"$LauncherVbs`" `"$AppUrl`""
    $shortcut.WorkingDirectory = $RepoRoot
    $shortcut.Description = "Dream Music Desktop App"
    if (Test-Path $IconIco) {
        $shortcut.IconLocation = "$IconIco,0"
    }
    $shortcut.Save()
}

Write-Output "INSTALLED_DESKTOP_SHORTCUT:$desktopLnk"
Write-Output "INSTALLED_STARTMENU_SHORTCUT:$startMenuLnk"
Write-Output "ICON_PATH:$IconIco"
