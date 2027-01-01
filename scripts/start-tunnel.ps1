# Dream Music - Start HTTPS Stack + Cloudflare Tunnel (1-click cordless mobile access)
$ErrorActionPreference = "Stop"

$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location $projectRoot
try {
  $tokenLine = $null
  if (Test-Path ".env") {
    $tokenLine = Select-String -Path ".env" -Pattern '^\s*CLOUDFLARE_TUNNEL_TOKEN\s*=\s*(.+)$' | Select-Object -First 1
  }
  if ($tokenLine -and $tokenLine.Matches[0].Groups[1].Value.Trim().Length -gt 0) {
    Write-Host "Starting Dream Music Docker stack with Cloudflare Named Tunnel..." -ForegroundColor Cyan
    docker compose --profile tunnel-named up -d
    if ($LASTEXITCODE -ne 0) {
      throw "docker compose failed with exit code $LASTEXITCODE"
    }
    Write-Host ""
    Write-Host "Cloudflare Named Tunnel is running (using CLOUDFLARE_TUNNEL_TOKEN from .env)." -ForegroundColor Green
    Write-Host "Open your configured Cloudflare domain on your phone (4G or Wi-Fi)." -ForegroundColor Green
    exit 0
  }

  Write-Host "Starting Dream Music Docker stack with Cloudflare Quick Tunnel..." -ForegroundColor Cyan
  docker compose --profile tunnel up -d
  if ($LASTEXITCODE -ne 0) {
    throw "docker compose failed with exit code $LASTEXITCODE"
  }

  Write-Host "Waiting for Cloudflare Quick Tunnel HTTPS URL..." -ForegroundColor Yellow
  $url = $null
  $prevPref = $ErrorActionPreference
  $ErrorActionPreference = "Continue"
  $startedAt = (cmd /c 'docker inspect -f "{{.State.StartedAt}}" dream_tunnel 2>NUL') | Out-String
  $startedAt = $startedAt.Trim()
  for ($i = 0; $i -lt 30; $i++) {
    $logCmd = if ($startedAt) {
      "docker logs --since `"$startedAt`" dream_tunnel 2>&1"
    } else {
      "docker logs dream_tunnel --tail 80 2>&1"
    }
    $logs = (cmd /c $logCmd) | Out-String
    $matches = [regex]::Matches($logs, 'https://[a-z0-9-]+\.trycloudflare\.com')
    if ($matches.Count -gt 0) {
      $url = $matches[$matches.Count - 1].Value
      break
    }
    Start-Sleep -Seconds 1
  }

  $ready = $false
  if ($url) {
    Write-Host "Verifying DNS & HTTPS readiness for $url ..." -ForegroundColor Yellow
    for ($j = 0; $j -lt 15; $j++) {
      $code = (cmd /c "curl.exe -s -o NUL -w `"%{http_code}`" `"$url/health`" 2>NUL") | Out-String
      if ($code.Trim() -eq "200") {
        $ready = $true
        break
      }
      Start-Sleep -Seconds 1
    }
  }
  $ErrorActionPreference = $prevPref

  Write-Host ""
  if ($url) {
    Write-Host "==================================================================" -ForegroundColor Green
    Write-Host "  DREAM MUSIC HTTPS LINK (MO TREN DIEN THOAI 4G/WI-FI KHONG DAY)  " -ForegroundColor Green
    Write-Host "  $url" -ForegroundColor White
    if ($ready) {
      Write-Host "  Trang thai: SAN SANG (HTTPS 200 OK)" -ForegroundColor Green
    } else {
      Write-Host "  Trang thai: DNS dang cap nhat, doi them 5-10 giay roi F5 lai." -ForegroundColor Yellow
    }
    Write-Host "==================================================================" -ForegroundColor Green
    Write-Host "  - Web / PWA: Mo link tren Chrome hoac Safari -> Add to Home Screen" -ForegroundColor Gray
    Write-Host "  - App Android (.apk): Mo link tren dien thoai -> bam 'Tai App Android'" -ForegroundColor Gray
    Write-Host "    hoac dan link nay vao muc Dia chi Server trong app Dream Music." -ForegroundColor Gray
    Write-Host "  - De tat tunnel: docker compose --profile tunnel stop tunnel" -ForegroundColor DarkGray
  } else {
    Write-Host "Chua thay link trong log dream_tunnel. Chay 'docker logs dream_tunnel --tail 40' de kiem tra." -ForegroundColor Red
  }
} finally {
  Pop-Location
}
