# Connect to the API EC2 instance via SSM (Windows-friendly).
# Prepends Session Manager plugin to PATH so "aws ssm start-session" works even when
# the IDE terminal was started before PATH was updated.
#
# Usage (from repo root or this folder):
#   .\infra\ec2\scripts\ssm-connect.ps1
#   $env:AWS_REGION = "eu-north-1"; .\infra\ec2\scripts\ssm-connect.ps1

$ErrorActionPreference = "Stop"

$PluginBin = "C:\Program Files\Amazon\SessionManagerPlugin\bin"
$PluginExe = Join-Path $PluginBin "session-manager-plugin.exe"

if (-not (Test-Path $PluginExe)) {
  Write-Error @"
Session Manager plugin not found at:
  $PluginExe

Install: https://s3.amazonaws.com/session-manager-downloads/plugin/latest/windows/SessionManagerPluginSetup.exe
See: docs/installation/ec2-api-deployment.md
"@
}

# Ensure this process (and child aws.exe) can find the plugin
$env:Path = "$PluginBin;$env:Path"

if (-not (Get-Command session-manager-plugin -ErrorAction SilentlyContinue)) {
  Write-Error "session-manager-plugin still not on PATH after prepend."
}

$Region = if ($env:AWS_REGION) { $env:AWS_REGION } else { "eu-north-1" }
$TfDir = Resolve-Path (Join-Path $PSScriptRoot "..\terraform")

Push-Location $TfDir
try {
  $target = terraform output -raw ec2_instance_id 2>&1
  if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($target)) {
    throw "Could not read ec2_instance_id from terraform output in $TfDir. Run terraform apply first."
  }
  Write-Host "Starting SSM session to $target (region $Region)..." -ForegroundColor Cyan
  aws ssm start-session --target $target.Trim() --region $Region
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
  Pop-Location
}
