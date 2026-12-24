param(
    [switch]$ClearProfileCache
)

$ErrorActionPreference = "Stop"

$desktopLnk = Join-Path ([Environment]::GetFolderPath("Desktop")) "Dream Music.lnk"
$startMenuLnk = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Dream Music.lnk"

foreach ($lnkPath in @($desktopLnk, $startMenuLnk)) {
    if (Test-Path $lnkPath) {
        Remove-Item -Force $lnkPath
        Write-Output "REMOVED:$lnkPath"
    }
}

if ($ClearProfileCache) {
    $profileDir = Join-Path $env:LOCALAPPDATA "DreamMusicDesktop"
    if (Test-Path $profileDir) {
        Remove-Item -Recurse -Force $profileDir
        Write-Output "REMOVED_PROFILE:$profileDir"
    }
}

Write-Output "UNINSTALL_COMPLETE"
