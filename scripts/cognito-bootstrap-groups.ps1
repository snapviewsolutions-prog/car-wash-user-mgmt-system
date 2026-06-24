<#
.SYNOPSIS
    One-time: create Cognito groups (used as RBAC roles with admin-add-user-to-group).

.EXAMPLE
    .\cognito-bootstrap-groups.ps1 -UserPoolId "us-east-1_xxxx" `
      -GroupNames @("admin","operator","readonly")
#>

param(
    [Parameter(Mandatory)]
    [string] $UserPoolId,

    [Parameter(Mandatory)]
    [string[]] $GroupNames
)

$ErrorActionPreference = 'Continue'

foreach ($name in $GroupNames) {
    $n = $name.Trim()
    if ([string]::IsNullOrWhiteSpace($n)) { continue }

    Write-Host "Creating group '$n'..."
    aws cognito-idp create-group `
        --user-pool-id $UserPoolId `
        --group-name $n `
        --description "Auto-created $($n)" 2>$null

    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Group '$n' may already exist or command failed (exit $LASTEXITCODE)."
    }
}

Write-Host "Bootstrap finished (existing groups typically cause a harmless failure)."
