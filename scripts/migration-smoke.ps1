# Phase 10 - migration smoke (Docker + API tests + contract curls)
# Requires: Docker Desktop, Dart SDK, Flutter optional for app integration test.
# Exit 0 when all checks pass.

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$dockerDir = Join-Path $repoRoot 'infra\docker'
$apiServer = Join-Path $repoRoot 'apps\api_server'
$composeFile = Join-Path $dockerDir 'docker-compose.dev.yml'

function Wait-PostgresReady {
  param([int]$TimeoutSeconds = 120)
  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  do {
    docker compose -f $composeFile exec -T postgres pg_isready -U carwash -d carwash 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { return }
    if ((Get-Date) -gt $deadline) {
      throw 'Postgres did not become ready in time'
    }
    Start-Sleep -Seconds 2
  } while ($true)
}

function Wait-ApiHealthy {
  param([int]$TimeoutSeconds = 60)
  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  do {
    try {
      $health = Invoke-RestMethod -Uri 'http://127.0.0.1:8080/health' -TimeoutSec 2
      if ($health.status -eq 'ok') { return }
    } catch {
      # server still starting
    }
    if ((Get-Date) -gt $deadline) {
      throw 'API server did not become healthy in time'
    }
    Start-Sleep -Seconds 1
  } while ($true)
}

Write-Host '== Phase 10.0 - Docker compose ==' -ForegroundColor Cyan
Push-Location $dockerDir
try {
  docker compose -f docker-compose.dev.yml up -d
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  Wait-PostgresReady

  Write-Host '== Applying API SQL migrations ==' -ForegroundColor Cyan
  $migrationsDir = Join-Path $repoRoot 'apps\api_server\migrations'
  Get-ChildItem $migrationsDir -Filter '*.sql' | Sort-Object Name | ForEach-Object {
    Write-Host "  $($_.Name)"
    Get-Content $_.FullName | docker compose -f $composeFile exec -T postgres psql -U carwash -d carwash -v ON_ERROR_STOP=1
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }
} finally {
  Pop-Location
}

Write-Host '== Phase 10.1 - API server + dart test ==' -ForegroundColor Cyan
Push-Location $apiServer
$serverProcess = $null
$startedServer = $false
try {
  try {
    $existing = Invoke-RestMethod -Uri 'http://127.0.0.1:8080/health' -TimeoutSec 2
    if ($existing.status -ne 'ok') { throw 'unhealthy' }
    Write-Host 'Reusing API server on http://127.0.0.1:8080'
  } catch {
    $serverProcess = Start-Process `
      -FilePath 'dart' `
      -ArgumentList 'run', 'bin/server.dart' `
      -PassThru `
      -WindowStyle Hidden
    $startedServer = $true
    Wait-ApiHealthy
  }

  dart test -j 1
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  Write-Host '== Phase 10.3 - Contract curls ==' -ForegroundColor Cyan
  $health = Invoke-RestMethod -Uri 'http://127.0.0.1:8080/health'
  if ($health.status -ne 'ok') { throw 'GET /health failed' }

  $login = Invoke-RestMethod `
    -Uri 'http://127.0.0.1:8080/auth/login' `
    -Method Post `
    -ContentType 'application/json' `
    -Body '{"enterpriseId":"demo-enterprise","email":"owner@demo.local","password":"Demo123!"}'
  if (-not $login.accessToken) { throw 'POST /auth/login missing accessToken' }

  $summary = Invoke-RestMethod `
    -Uri 'http://127.0.0.1:8080/analytics/summary?period=week&centerId=demo-center-1' `
    -Headers @{ Authorization = "Bearer $($login.accessToken)" }
  if ($null -eq $summary.jobsCount) { throw 'GET /analytics/summary missing jobsCount' }

  Write-Host "Contract OK - jobsCount=$($summary.jobsCount) revenue=$($summary.revenue)"
} finally {
  if ($startedServer -and $serverProcess -and -not $serverProcess.HasExited) {
    Stop-Process -Id $serverProcess.Id -Force -ErrorAction SilentlyContinue
  }
  Pop-Location
}

Write-Host 'Migration smoke passed.' -ForegroundColor Green
exit 0
