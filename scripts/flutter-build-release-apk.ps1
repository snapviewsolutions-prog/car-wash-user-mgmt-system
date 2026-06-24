# Phase 11.2 — Build a release APK with a configurable API base URL.
# Usage:
#   .\scripts\flutter-build-release-apk.ps1
#   .\scripts\flutter-build-release-apk.ps1 -ApiBaseUrl https://api.example.com

param(
  [string]$ApiBaseUrl = 'http://10.0.2.2:8080'
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$flutterApp = Join-Path $repoRoot 'apps\flutter_app'

Write-Host "Building release APK with API_BASE_URL=$ApiBaseUrl" -ForegroundColor Cyan
Push-Location $flutterApp
try {
  flutter build apk --release --dart-define=API_BASE_URL=$ApiBaseUrl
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
