# Create or update an account-level AWS Budget (must use us-east-1 API endpoint).
# CloudFormation AWS::Budgets::Budget is not available in all stack regions (e.g. ap-south-2).
#
# Usage:
#   .\scripts\ensure-monthly-budget.ps1 `
#     -EnterpriseSlug khalidco `
#     -BudgetAlertEmail ops@example.com `
#     -Region ap-south-2

param(
  [Parameter(Mandatory = $true)]
  [ValidatePattern('^[a-z0-9-]+$')]
  [string]$EnterpriseSlug,

  [Parameter(Mandatory = $true)]
  [string]$BudgetAlertEmail,

  [string]$Region = 'ap-south-2',
  [string]$Stage = 'prod',
  [decimal]$BudgetLimitUsd = 2
)

$ErrorActionPreference = 'Stop'
# Inherits AWS_PROFILE from deploy-client-stack.ps1 when set.

$budgetsRegion = 'us-east-1'
$accountId = aws sts get-caller-identity --query Account --output text
$budgetName = "carwash-$EnterpriseSlug-$Stage-monthly"

$budgetBody = @{
  BudgetName   = $budgetName
  BudgetLimit  = @{
    Amount = "$BudgetLimitUsd"
    Unit   = 'USD'
  }
  BudgetType   = 'COST'
  TimeUnit     = 'MONTHLY'
  CostFilters  = @{
    Region = @($Region)
  }
}

$notificationTemplate = @{
  ComparisonOperator = 'GREATER_THAN'
  Threshold          = 100
  ThresholdType      = 'PERCENTAGE'
}

$notificationsBody = @(
  @{
    Notification = $notificationTemplate + @{ NotificationType = 'ACTUAL' }
    Subscribers  = @(@{ SubscriptionType = 'EMAIL'; Address = $BudgetAlertEmail })
  },
  @{
    Notification = $notificationTemplate + @{ NotificationType = 'FORECASTED' }
    Subscribers  = @(@{ SubscriptionType = 'EMAIL'; Address = $BudgetAlertEmail })
  }
)

$tmpdir = [System.IO.Path]::GetTempPath()
$budgetFile = Join-Path $tmpdir "carwash-budget-$budgetName.json"
$notificationsFile = Join-Path $tmpdir "carwash-budget-notifications-$budgetName.json"
$budgetJson = $budgetBody | ConvertTo-Json -Depth 5
$notificationsJson = $notificationsBody | ConvertTo-Json -Depth 6
[System.IO.File]::WriteAllText($budgetFile, $budgetJson)
[System.IO.File]::WriteAllText($notificationsFile, $notificationsJson)

try {
  $createOutput = aws budgets create-budget `
    --account-id $accountId `
    --budget "file://$($budgetFile -replace '\\', '/')" `
    --notifications-with-subscribers "file://$($notificationsFile -replace '\\', '/')" `
    --region $budgetsRegion 2>&1

  if ($LASTEXITCODE -eq 0) {
    Write-Host "Created budget $budgetName (filtered to region $Region, limit `$$BudgetLimitUsd/month)." -ForegroundColor Green
    return
  }

  if ($createOutput -match 'DuplicateRecordException') {
    aws budgets update-budget `
      --account-id $accountId `
      --new-budget "file://$($budgetFile -replace '\\', '/')" `
      --region $budgetsRegion | Out-Null
    Write-Host "Updated budget $budgetName (filtered to region $Region, limit `$$BudgetLimitUsd/month)." -ForegroundColor Green
    Write-Host "Confirm the budget email subscription if this is a new address (check inbox for AWS Budgets link)." -ForegroundColor Yellow
    return
  }

  throw "aws budgets create-budget failed: $createOutput"
}
finally {
  Remove-Item -Path $budgetFile, $notificationsFile -ErrorAction SilentlyContinue
}
