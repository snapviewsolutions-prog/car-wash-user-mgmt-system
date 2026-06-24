<#
.SYNOPSIS
    Map Cognito User Pool ID-token claims → IAM principal/session tag keys via Identity Pools.

.PARAMETER PrincipalTagToClaimMap
    Keys = IAM principal tag keys (no colons).
    Values = claim names Cognito emits (often custom attrs use 'custom:name').

.EXAMPLE
    .\cognito-set-principal-tag-map.ps1 `
      -IdentityPoolId "us-east-1:xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx" `
      -UserPoolRegion "us-east-1" `
      -UserPoolId "us-east-1_abcdabcd" `
      -AppClientId "1234567890abcdefghij" `
      -PrincipalTagToClaimMap @{ department='custom:department'; tenant_id='custom:tenant_id'; roles='custom:roles' }

.EXAMPLE (auto-resolve provider string from DescribeIdentityPool)
    .\cognito-set-principal-tag-map.ps1 -IdentityPoolId "us-east-1:xxxxxxxx..." -DiscoverProvider `
      -PrincipalTagToClaimMap @{ tenant_id='custom:tenant_id' }
#>
param(
    [Parameter(Mandatory)]
    [string] $IdentityPoolId,

    # Full provider name if you copied it already from describe-identity-pool
    [string] $IdentityProviderNameExact,

    [string] $UserPoolRegion = $null,
    [string] $UserPoolId,
    [string] $AppClientId,

    [Parameter(Mandatory)]
    [hashtable] $PrincipalTagToClaimMap,

    [switch] $DiscoverProvider,

    # When true Cognito Identity also maps built-in defaults (often sub/username clientId)
    [switch] $UseDefaults
)

$ErrorActionPreference = 'Stop'

function Assert-AwsExit {
    param([string] $Step)
    if ($LASTEXITCODE -ne 0) { throw "${Step}: AWS CLI failed (exit $LASTEXITCODE)." }
}

if (-not [string]::IsNullOrWhiteSpace($IdentityProviderNameExact)) {
    $providerName = $IdentityProviderNameExact.Trim()
}
elseif ($DiscoverProvider) {
    $json = aws cognito-identity describe-identity-pool --identity-pool-id $IdentityPoolId | ConvertFrom-Json

    # ProviderName differs by console/CLI provisioning; grab first Cognito-user-pool-ish entry
    $cands = @($json.CognitoIdentityProviders | Where-Object {
            $_.ProviderName -match '^cognito-idp\.'
        })

    if ($cands.Count -lt 1) {
        throw 'Could not infer ProviderName — pass -IdentityProviderNameExact from describe-identity-pool.'
    }

    $providerName = [string]$cands[0].ProviderName

    if (-not [string]::IsNullOrWhiteSpace($UserPoolId)) {
        if ($providerName -notmatch [regex]::Escape($UserPoolId)) {
            Write-Warning "Discovered ProviderName does not visibly contain '$UserPoolId'; double-check.`nUsing: $providerName"
        }
    }
}
elseif (-not ([string]::IsNullOrWhiteSpace($UserPoolRegion)) -and
        -not ([string]::IsNullOrWhiteSpace($UserPoolId)) -and
        -not ([string]::IsNullOrWhiteSpace($AppClientId))) {
    # Common Amazon Cognito naming pattern (still verify via describe output if ambiguous)
    $providerName = "cognito-idp.$UserPoolRegion.amazonaws.com/${UserPoolId}:${AppClientId}"
}
else {
    throw 'Supply -IdentityProviderNameExact, or (-DiscoverProvider), or (-UserPoolRegion + -UserPoolId + -AppClientId).'
}

# PrincipalTags shorthand for AWS CLI: key1=value1,key2=value2
$principalTagsKv = (
    ($PrincipalTagToClaimMap.GetEnumerator() | Sort-Object Key | ForEach-Object {
            '{0}={1}' -f $_.Key, $_.Value
        }) -join ',')

if (-not [string]::IsNullOrWhiteSpace($principalTagsKv)) {
    if ($UseDefaults) {
        aws cognito-identity set-principal-tag-attribute-map `
            --identity-pool-id $IdentityPoolId `
            --identity-provider-name $providerName `
            --use-defaults `
            --principal-tags $principalTagsKv | Out-Null
        Assert-AwsExit -Step 'set-principal-tag-attribute-map (with defaults)'
    }
    else {
        aws cognito-identity set-principal-tag-attribute-map `
            --identity-pool-id $IdentityPoolId `
            --identity-provider-name $providerName `
            --no-use-defaults `
            --principal-tags $principalTagsKv | Out-Null
        Assert-AwsExit -Step 'set-principal-tag-attribute-map (no defaults)'
    }
}

Write-Host "ProviderName resolved to: $providerName"
Write-Host 'Done.'
