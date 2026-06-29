# Deploy a per-client serverless stack (Phase 0+).
#
# Usage:
#   .\scripts\deploy-client-stack.ps1 `
#     -EnterpriseSlug khalidco `
#     -EnterpriseId KhalidCoCarwash `
#     -Profile client-prod `
#     -BudgetAlertEmail ops@example.com
#
# First deploy uses sam deploy --guided; subsequent deploys use sam deploy.

param(
  [Parameter(Mandatory = $true)]
  [ValidatePattern('^[a-z0-9-]+$')]
  [string]$EnterpriseSlug,

  [Parameter(Mandatory = $true)]
  [string]$EnterpriseId,

  [string]$Profile = '',
  [string]$Region = 'ap-south-2',
  [string]$Stage = 'prod',
  [string]$BudgetAlertEmail = '',
  [decimal]$BudgetLimitUsd = 2,
  [switch]$Guided,
  [switch]$BuildOnly
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root

try {
  if ($Profile) {
    $env:AWS_PROFILE = $Profile
  }

  $stackName = "carwash-$EnterpriseSlug-$Stage"
  $paramOverrides = @(
    "Stage=`"$Stage`""
    "EnterpriseSlug=`"$EnterpriseSlug`""
    "EnterpriseId=`"$EnterpriseId`""
  )

  Write-Host "Building SAM application for stack $stackName..." -ForegroundColor Cyan
  sam build

  if ($BuildOnly) {
    Write-Host "Build complete (--BuildOnly)." -ForegroundColor Green
    return
  }

  $deployArgs = @(
    'deploy',
    '--stack-name', $stackName,
    '--region', $Region,
    '--resolve-s3',
    '--capabilities', 'CAPABILITY_IAM',
    '--parameter-overrides'
  ) + ($paramOverrides -join ' ')

  if ($Guided) {
    $deployArgs += '--guided'
  } else {
    $deployArgs += @('--no-confirm-changeset')
  }

  Write-Host "Deploying $stackName to $Region..." -ForegroundColor Cyan
  & sam @deployArgs

  Write-Host "`nStack outputs:" -ForegroundColor Cyan
  aws cloudformation describe-stacks `
    --stack-name $stackName `
    --region $Region `
    --query "Stacks[0].Outputs" `
    --output table

  $apiUrl = aws cloudformation describe-stacks `
    --stack-name $stackName `
    --region $Region `
    --query "Stacks[0].Outputs[?OutputKey=='TenantApiUrl'].OutputValue" `
    --output text

  if ($BudgetAlertEmail) {
    Write-Host "`nEnsuring monthly cost budget..." -ForegroundColor Cyan
    & "$PSScriptRoot\ensure-monthly-budget.ps1" `
      -EnterpriseSlug $EnterpriseSlug `
      -Stage $Stage `
      -Region $Region `
      -BudgetAlertEmail $BudgetAlertEmail `
      -BudgetLimitUsd $BudgetLimitUsd
  }

  if ($apiUrl) {
    Write-Host "`nNext steps:" -ForegroundColor Yellow
    Write-Host "  1. Verify health: curl.exe -sS $apiUrl/health"
    Write-Host "  2. Update Discovery tenant apiBaseUrl to: $apiUrl"
    Write-Host "     Edit infra/discovery/sample-tenant.json then run seed-tenant.ps1 on the platform account."
    if ($BudgetAlertEmail) {
      Write-Host "  3. Confirm AWS Budgets email subscription (inbox link from AWS)."
      Write-Host "  4. See docs/serverless/README.md for Phase 1+ checklist."
    } else {
      Write-Host "  3. See docs/serverless/README.md for Phase 1+ checklist."
    }
  }
}
finally {
  Pop-Location
}
