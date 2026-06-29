# Seed one enterprise row into the Discovery DynamoDB registry.
# Usage: .\scripts\seed-tenant.ps1 -TableName carwash-tenant-registry-prod [-ItemFile sample-tenant.json]

param(
  [Parameter(Mandatory = $true)]
  [string]$TableName,

  [string]$ItemFile = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $ItemFile) {
  $ItemFile = Join-Path $root 'sample-tenant.json'
}

$itemPath = Resolve-Path $ItemFile
aws dynamodb put-item --table-name $TableName --item "file://$itemPath"
Write-Host "Seeded $(Split-Path -Leaf $itemPath) into $TableName" -ForegroundColor Green
