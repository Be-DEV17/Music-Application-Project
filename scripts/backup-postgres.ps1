param(
    [string]$ContainerName = "dream_postgres",
    [string]$Database = "dream_music",
    [string]$DbUser = "dream",
    [string]$OutputDir = "$PSScriptRoot\..\backups\postgres",
    [int]$RetentionDays = 14,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

$timestamp = (Get-Date).ToUniversalTime().ToString("yyyyMMdd_HHmmssZ")
$sqlFile = Join-Path $OutputDir "dream_music_$timestamp.sql"
$gzFile = "$sqlFile.gz"

if ($DryRun) {
    Write-Output "[DRY-RUN] Would dump container '$ContainerName' ($Database as $DbUser) -> $gzFile (retention: $RetentionDays days)"
    exit 0
}

Write-Output "Backing up PostgreSQL database '$Database' from container '$ContainerName'..."
docker exec $ContainerName pg_dump -U $DbUser -d $Database --clean --if-exists --no-owner | Out-File -FilePath $sqlFile -Encoding utf8
if ($LASTEXITCODE -ne 0) {
    throw "pg_dump failed with exit code $LASTEXITCODE"
}

# Compress to .sql.gz using .NET GZipStream (no external gzip binary required on Windows)
$inStream = [System.IO.File]::OpenRead($sqlFile)
$outStream = [System.IO.File]::Create($gzFile)
$gzip = New-Object System.IO.Compression.GZipStream($outStream, [System.IO.Compression.CompressionMode]::Compress)
try {
    $inStream.CopyTo($gzip)
} finally {
    $gzip.Dispose()
    $outStream.Dispose()
    $inStream.Dispose()
}
Remove-Item -Path $sqlFile -Force

$sizeKb = [Math]::Round((Get-Item $gzFile).Length / 1KB, 2)
Write-Output "Backup created: $gzFile ($sizeKb KB)"

# Rotate backups older than RetentionDays
$cutoff = (Get-Date).AddDays(-$RetentionDays)
Get-ChildItem -Path $OutputDir -Filter "dream_music_*.sql.gz" |
    Where-Object { $_.LastWriteTime -lt $cutoff } |
    ForEach-Object {
        Write-Output "Pruning expired backup: $($_.Name)"
        Remove-Item -Path $_.FullName -Force
    }
