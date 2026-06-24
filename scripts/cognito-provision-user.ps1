<#
.SYNOPSIS
    Create a Cognito user, set a permanent password, set custom attributes (`custom:*`),
    and optionally add Cognito groups (omit for tag-only access control).

.NOTES
    - Pool must use email as username (matches create-user-pool.json).
    - Password must satisfy your pool policy (e.g. 12+ chars, upper/lower/digit/symbol).
    - "Roles" for **tags / ABAC** use `custom:roles` (+ Identity Pool tag mapping).
      See docs\cognito-tags-from-custom-attributes.md — skip `-Groups` or pass `@()`.

.EXAMPLE
    .\cognito-provision-user.ps1 -UserPoolId "us-east-1_xxxx" `
      -Email "alice@example.com" `
      -Password "ChangeMe!2345" `
      -Department "finance" `
      -TenantId "acct-001" `
      -CustomRolesCsv "readonly,s3-ingest" `
      -Groups @("finance-users","readonly")

.EXAMPLE
    .\cognito-provision-user.ps1 -UserPoolId "us-east-1_xxxx" `
      -Email "alice@example.com" `
      -Password "ChangeMe!2345" `
      -TenantId "acct-001" `
      -Department "finance" `
      -CustomRolesCsv "readonly,s3-ingest" `
      -Groups @()

.EXAMPLE (password from prompt; not echoed cleanly on all hosts—prefer secure entry in production)
    $secure = Read-Host "Password" -AsSecureString
    .\cognito-provision-user.ps1 -UserPoolId "..." -Email "..." -SecurePassword $secure
#>

param(
    [Parameter(Mandatory)]
    [string] $UserPoolId,

    [Parameter(Mandatory)]
    [string] $Email,

    # Plain password (avoid in shared logs; prefer -SecurePassword)
    [Parameter(ParameterSetName = 'PlainPw')]
    [string] $Password,

    [Parameter(ParameterSetName = 'SecurePw')]
    [securestring] $SecurePassword,

    [string] $Department,
    [string] $TenantId,

    # Stored as custom attribute custom:roles (string). Use commas if multiple labels.
    [string] $CustomRolesCsv,

    # Cognito group names (create groups first — see cognito-bootstrap-groups.ps1).
    [string[]] $Groups = @(),

    [switch] $SkipEmailVerified
)

$ErrorActionPreference = 'Stop'

function Assert-AwsExit {
    param([string] $Step)
    if ($LASTEXITCODE -ne 0) {
        throw "${Step}: AWS CLI failed (exit $LASTEXITCODE)."
    }
}

function ConvertFrom-SecureStringPlain {
    param([securestring] $Secure)
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
}

if ($PSCmdlet.ParameterSetName -eq 'SecurePw') {
    $Password = ConvertFrom-SecureStringPlain -Secure $SecurePassword
}

if (-not $Password) {
    throw "Password required (-Password or -SecurePassword)."
}

$awsExe = Get-Command aws -ErrorAction SilentlyContinue
if (-not $awsExe) {
    throw "AWS CLI not found on PATH."
}

Write-Host "Creating user $Email ..."

# 1) Create user (suppress default invite email; avoids needing a temp password flow)
aws cognito-idp admin-create-user `
    --user-pool-id $UserPoolId `
    --username $Email `
    --user-attributes $("Name=email,Value=$Email") `
    --message-action SUPPRESS | Out-Null
Assert-AwsExit -Step 'admin-create-user'

# Optionally mark email verified (useful before your app trusts email_* claims)
if (-not $SkipEmailVerified) {
    aws cognito-idp admin-update-user-attributes `
        --user-pool-id $UserPoolId `
        --username $Email `
        --user-attributes "Name=email_verified,Value=true" | Out-Null
    Assert-AwsExit -Step 'admin-update-user-attributes email_verified'
}

# 2) Permanent password immediately (CONFIRMED; not FORCE_CHANGE_PASSWORD)
aws cognito-idp admin-set-user-password `
    --user-pool-id $UserPoolId `
    --username $Email `
    --password $Password `
    --permanent | Out-Null
Assert-AwsExit -Step 'admin-set-user-password'

Write-Host "Password set permanent; user CONFIRMED."

# 3) Custom attributes (match pool schema names → API uses custom:*)
$attrArgs = New-Object System.Collections.Generic.List[string]
if ($Department) { $attrArgs.Add("Name=custom:department,Value=$Department") }
if ($TenantId)   { $attrArgs.Add("Name=custom:tenant_id,Value=$TenantId") }
if ($CustomRolesCsv) { $attrArgs.Add("Name=custom:roles,Value=$CustomRolesCsv") }

if ($attrArgs.Count -gt 0) {
    $invokeArgs = @(
        'cognito-idp', 'admin-update-user-attributes',
        '--user-pool-id', $UserPoolId,
        '--username', $Email,
        '--user-attributes'
    ) + [string[]]$attrArgs.ToArray()

    & aws @invokeArgs | Out-Null
    Assert-AwsExit -Step 'admin-update-user-attributes custom attrs'
    Write-Host "Updated custom attributes: department / tenant_id / roles (as configured)."
}

# 4) Cognito groups (“roles” for policies / Identity Pools)
foreach ($g in $Groups) {
    if (-not [string]::IsNullOrWhiteSpace($g)) {
        aws cognito-idp admin-add-user-to-group `
            --user-pool-id $UserPoolId `
            --username $Email `
            --group-name $g.Trim() | Out-Null
        Assert-AwsExit -Step "admin-add-user-to-group $($g.Trim())"
        Write-Host "Added to group: $($g.Trim())"
    }
}

Write-Host "Done."
