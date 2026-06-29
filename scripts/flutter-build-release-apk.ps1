# Phase 11.2 — Build a release APK (optional default API URL; prefer install-time Server Setup).
# Usage:
#   .\scripts\flutter-build-release-apk.ps1
#   .\scripts\flutter-build-release-apk.ps1 -ApiBaseUrl https://api.example.com

param(
  [string]$ApiBaseUrl = '',
  [string]$DiscoveryBaseUrl = '',
  [switch]$ProductionInstall
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$flutterApp = Join-Path $repoRoot 'apps\flutter_app'

$defines = @()
if ($ApiBaseUrl) {
  $defines += "API_BASE_URL=$ApiBaseUrl"
} elseif (-not $DiscoveryBaseUrl -and -not $ProductionInstall) {
  $defines += 'API_BASE_URL=http://10.0.2.2:8080'
}
if ($DiscoveryBaseUrl) {
  $defines += "DISCOVERY_BASE_URL=$DiscoveryBaseUrl"
}
if ($ProductionInstall) {
  $defines += 'PRODUCTION_INSTALL=true'
}
$defineArgs = $defines | ForEach-Object { "--dart-define=$_" }

Write-Host "Building release APK with $($defines -join ', ')" -ForegroundColor Cyan
Push-Location $flutterApp
try {
  flutter build apk --release @defineArgs
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  $apk = Join-Path $flutterApp 'build\app\outputs\flutter-apk\app-release.apk'
  if (-not (Test-Path $apk)) {
    throw "Expected APK not found: $apk"
  }

  Write-Host "Release APK: $apk" -ForegroundColor Green
} finally {
  Pop-Location
}

exit 0
