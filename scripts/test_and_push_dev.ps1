param(
    [string]$CommitMessage = "chore: verified build and tests"
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot

Write-Host "=== 1. Running Dart Server Analyze & Tests ===" -ForegroundColor Cyan
Push-Location "$RepoRoot\apps\server"
dart pub get
if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
dart analyze --fatal-infos
if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
dart test
if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
Pop-Location

Write-Host "=== 2. Running Flutter Client Analyze & Tests ===" -ForegroundColor Cyan
Push-Location "$RepoRoot\apps\mobile"
flutter pub get
if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
flutter analyze
if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
flutter test
if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
Pop-Location

Write-Host "=== 3. All tests passed! Checking Git branch DEV ===" -ForegroundColor Green
Push-Location $RepoRoot
$branch = (git rev-parse --abbrev-ref HEAD).Trim()
if ($branch -ne "DEV") {
    git checkout DEV
    if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
}

$status = git status --porcelain
if ($status) {
    git add -A
    git commit -m $CommitMessage
    if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
}

git push origin DEV
$exitCode = $LASTEXITCODE
Pop-Location
exit $exitCode
