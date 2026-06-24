# Phase 9 — Flutter app automated verification
# Runs unit tests and optional API contract checks the app depends on.
# Exit 0 when all automated checks pass.

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$flutterApp = Join-Path $repoRoot 'apps\flutter_app'

Write-Host '== Phase 9.0 — Flutter analyze ==' -ForegroundColor Cyan
Push-Location $flutterApp
try {
  flutter analyze
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  Write-Host '== Phase 9.0 — Flutter unit tests ==' -ForegroundColor Cyan
  flutter test
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
  Pop-Location
}

Write-Host '== Phase 9 API contract (optional) ==' -ForegroundColor Cyan
try {
  $health = Invoke-RestMethod -Uri 'http://localhost:8080/health' -TimeoutSec 3
  Write-Host "API health: $($health.status)"
} catch {
  Write-Host 'SKIP: API not running on http://localhost:8080 (start docker + dart run bin/server.dart for contract checks)' -ForegroundColor Yellow
  Write-Host 'Phase 9 automated checks passed (Flutter only).' -ForegroundColor Green
  exit 0
}

$bootstrap = Invoke-RestMethod -Uri 'http://localhost:8080/enterprise/demo-enterprise/bootstrap'
if (-not $bootstrap.enterpriseId) { throw 'Bootstrap missing enterpriseId' }
if ($bootstrap.centers.Count -lt 1) { throw 'Bootstrap missing centers' }
Write-Host "Bootstrap OK: $($bootstrap.centers.Count) center(s)"

$owner = (Invoke-RestMethod -Uri 'http://localhost:8080/auth/login' -Method Post `
  -ContentType 'application/json' `
  -Body '{"enterpriseId":"demo-enterprise","email":"owner@demo.local","password":"Demo123!"}').accessToken

$summary = Invoke-RestMethod `
  -Uri 'http://localhost:8080/analytics/summary?period=week&centerId=demo-center-1' `
  -Headers @{ Authorization = "Bearer $owner" }

Write-Host "Analytics summary: jobsCount=$($summary.jobsCount) revenue=$($summary.revenue)"

Write-Host 'Phase 9 automated + API contract checks passed.' -ForegroundColor Green
exit 0
