# Seed enterprise data into ops DynamoDB (after stack deploy).
#
# Usage:
#   node scripts/seed-enterprise.js `
#     --table carwash-ops-khalidco-prod `
#     --enterprise-id KhalidCoCarwash

param(
  [Parameter(Mandatory = $true)]
  [string]$TableName,

  [Parameter(Mandatory = $true)]
  [string]$EnterpriseId,

  [string]$OwnerEmail = 'sreeragamsr@gmail.com',
  [string]$OwnerPassword = 'ChangeMe123!',
  [string]$Name = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
  npm install --prefix functions/api --silent 2>$null
  $args = @(
    'scripts/seed-enterprise.js',
    '--table', $TableName,
    '--enterprise-id', $EnterpriseId,
    '--owner-email', $OwnerEmail,
    '--owner-password', $OwnerPassword
  )
  if ($Name) { $args += @('--name', $Name) }
  node @args
}
finally {
  Pop-Location
}
