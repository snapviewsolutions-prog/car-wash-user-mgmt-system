# Reset daily Athena sync quota counters in DynamoDB.
#
# Usage (single user):
#   .\scripts\reset-sync-quota.ps1 `
#     -TableName carwash-sync-quota-khalidco-prod `
#     -EnterpriseId KhalidCoCarwash `
#     -UserId KhalidCoCarwash-user-123
#
# Usage (all users today):
#   .\scripts\reset-sync-quota.ps1 `
#     -TableName carwash-sync-quota-khalidco-prod `
#     -EnterpriseId KhalidCoCarwash `
#     -AllUsers

param(
  [Parameter(Mandatory = $true)]
  [string]$TableName,

  [Parameter(Mandatory = $true)]
  [string]$EnterpriseId,

  [string]$UserId = '',
  [switch]$AllUsers,
  [string]$Date = ''
)

$ErrorActionPreference = 'Stop'
if (-not $UserId -and -not $AllUsers) {
  throw 'Pass -UserId <id> or -AllUsers'
}

$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
  $args = @(
    'scripts/reset-sync-quota.js',
    '--table', $TableName,
    '--enterprise-id', $EnterpriseId
  )
  if ($UserId) { $args += @('--user-id', $UserId) }
  if ($AllUsers) { $args += '--all-users' }
  if ($Date) { $args += @('--date', $Date) }
  node @args
}
finally {
  Pop-Location
}
