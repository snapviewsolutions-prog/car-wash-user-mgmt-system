<#
.SYNOPSIS
    Update a Cognito app client READ permissions so listed custom (/standard)
    claims are present on tokens (needed before Identity Pool can map claims to STS tags).

.EXAMPLE
    .\cognito-enable-id-token-custom-claims.ps1 `
      -UserPoolId "us-east-1_xxxx" `
      -ClientId "xxxxxxxxxxxxxxxxxxxxxxxxxx" `
      -CustomClaimNames @("custom:department","custom:tenant_id","custom:roles")

.NOTES
    Merges your list with Cognito-required basics (openid/email/profile) so callers
    are not dropped unintentionally.

    IMPORTANT: Cognito partially updates clients; if yours uses OAuth Hosted UI URLs,
    re-check callback/logout scopes in the console after a production change.

    If your client already has ExplicitAuthFlows configured, those values are re-sent unchanged.
#>
param(
    [Parameter(Mandatory)]
    [string] $UserPoolId,

    [Parameter(Mandatory)]
    [string] $ClientId,

    [Parameter(Mandatory)]
    [string[]] $CustomClaimNames
)

$ErrorActionPreference = 'Stop'

function Assert-AwsExit {
    param([string] $Step)
    if ($LASTEXITCODE -ne 0) { throw "${Step}: AWS CLI failed (exit $LASTEXITCODE)." }
}

Write-Host 'Fetching app client metadata...'

$describeJson = aws cognito-idp describe-user-pool-client `
    --user-pool-id $UserPoolId `
    --client-id $ClientId `
    --output json
Assert-AwsExit -Step 'describe-user-pool-client'

$root = $describeJson | ConvertFrom-Json
$uc = $root.UserPoolClient

$current = @()
if ($null -ne $uc.ReadAttributes) {
    $current = @( $uc.ReadAttributes )
}

if (-not ($current | Where-Object { $_ -eq 'openid' -or $_ -eq 'profile' -or $_ -eq 'email' })) {
    foreach ($basis in @('openid', 'profile', 'email')) {
        if ($current -notcontains $basis) { $current += $basis }
    }
}

foreach ($c in $CustomClaimNames) {
    $t = $c.Trim()
    if (-not [string]::IsNullOrWhiteSpace($t) -and ($current -notcontains $t)) {
        $current += $t
    }
}

$flat = New-Object System.Collections.Generic.List[string]
$flat.Add('cognito-idp')
$flat.Add('update-user-pool-client')
$flat.Add('--user-pool-id')
$flat.Add($UserPoolId)
$flat.Add('--client-id')
$flat.Add($ClientId)
$flat.Add('--read-attributes')

foreach ($a in ($current | Select-Object -Unique)) {
    if (-not [string]::IsNullOrWhiteSpace($a)) { $flat.Add($a) }
}

if ($null -ne $uc.ExplicitAuthFlows -and (@($uc.ExplicitAuthFlows).Count -gt 0)) {
    $flat.Add('--explicit-auth-flows')
    foreach ($f in @( $uc.ExplicitAuthFlows )) {
        $flat.Add([string]$f)
    }
}

Write-Host ('Writing ReadAttributes ({0}) to client (tags need these claims).' -f (($current | Select-Object -Unique).Count))

if ($uc.AllowedOAuthFlowsUserPoolClient -eq $true) {
    Write-Warning (
        'This client uses Hosted UI OAuth. Double-check AllowedOAuthFlows, Scopes, and Callback URLs remain correct in AWS Console.'
    )
}

& aws @($flat.ToArray()) | Out-Null
Assert-AwsExit -Step 'update-user-pool-client'

Write-Host 'Done.'
