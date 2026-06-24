# Phase 11 — Production-shaped deploy verification
# 1. Prod docker compose up + health check
# 2. Stack survives restart
# 3. Release APK build (optional skip with -SkipApk)
#
# Usage:
#   .\scripts\phase11-verify.ps1
#   .\scripts\phase11-verify.ps1 -SkipApk

param(
  [switch]$SkipApk
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$dockerDir = Join-Path $repoRoot 'infra\docker'
$composeFile = Join-Path $dockerDir 'docker-compose.prod.yml'
$envFile = Join-Path $dockerDir '.env'
$envExample = Join-Path $dockerDir '.env.prod.example'

function Wait-ApiHealthy {
  param(
    [string]$BaseUrl = 'http://127.0.0.1:8080',
    [int]$TimeoutSeconds = 120
  )
  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  do {
    try {
      $health = Invoke-RestMethod -Uri "$BaseUrl/health" -TimeoutSec 3
      if ($health.status -eq 'ok') { return }
    } catch {
      # API still starting (postgres init, minio bucket setup, etc.)
    }
    if ((Get-Date) -gt $deadline) {
      throw "API did not become healthy at $BaseUrl within ${TimeoutSeconds}s"
    }
    Start-Sleep -Seconds 2
  } while ($true)
}

if (-not (Test-Path $envFile)) {
  Write-Host 'Creating infra/docker/.env from .env.prod.example (edit secrets for real deploy)' -ForegroundColor Yellow
  Copy-Item $envExample $envFile
}

Write-Host '== Phase 11.1 — Prod docker compose ==' -ForegroundColor Cyan
Push-Location $dockerDir
try {
  docker compose -f docker-compose.prod.yml up -d --build
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  $apiPort = '8080'
  foreach ($line in Get-Content $envFile) {
    if ($line -match '^\s*API_PORT\s*=\s*(\d+)\s*$') {
      $apiPort = $Matches[1]
      break
    }
  }
  $apiUrl = "http://127.0.0.1:$apiPort"

  Wait-ApiHealthy -BaseUrl $apiUrl
  $health = Invoke-RestMethod -Uri "$apiUrl/health"
  Write-Host "Health OK: $($health.status)"

  Write-Host '== Phase 11.1 — Restart survival ==' -ForegroundColor Cyan
  docker compose -f docker-compose.prod.yml restart
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  Wait-ApiHealthy -BaseUrl $apiUrl
  $healthAfter = Invoke-RestMethod -Uri "$apiUrl/health"
  if ($healthAfter.status -ne 'ok') { throw 'Health check failed after restart' }
  Write-Host 'Stack survived restart.'
} finally {
  Pop-Location
}

if (-not $SkipApk) {
  Write-Host '== Phase 11.2 — Release APK ==' -ForegroundColor Cyan
  & (Join-Path $repoRoot 'scripts\flutter-build-release-apk.ps1') -ApiBaseUrl $apiUrl
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} else {
  Write-Host 'Skipped APK build (-SkipApk).' -ForegroundColor Yellow
}

Write-Host 'Phase 11 verification passed.' -ForegroundColor Green
exit 0
