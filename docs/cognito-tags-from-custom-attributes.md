# Tags from Cognito User Pool custom attributes (S3 ABAC-style)

Your pool defines `custom:department`, `custom:tenant_id`, and `custom:roles`. Those attributes exist on **users**. To enforce access in IAM/S3 via **principal session tags**, you connect the User Pool to a **Cognito Identity Pool** and map attributes → STS tags (`set-principal-tag-attribute-map`).

## Requirements

1. **User Pool** with custom schema (your `create-user-pool.json`).
2. **User Pool app client** (with **read permission** so custom claims appear on the ID token).
3. **Identity Pool** with that User Pool + client configured as an identity provider.
4. **`set-principal-tag-attribute-map`** on that provider mapping **claim names** → **IAM tag keys** (tag keys appear as `aws:PrincipalTag/key` in IAM).
5. IAM **authenticated role** trusted by Cognito Identity, with S3 policies that reference `aws:PrincipalTag/…`.

Important: Custom attributes appear in tokens only when the **app client** allows reading those attributes (`read-attributes` / console “Read” on custom attributes).

## Quick PowerShell snippets

Resolve the Identity Provider **name** Cognito Identity expects (use this verbatim for tag mapping):

```powershell
$IdentityPoolId = 'us-east-1:xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx'

aws cognito-identity describe-identity-pool `
  --identity-pool-id $IdentityPoolId `
  --query "CognitoIdentityProviders[?starts_with(ProviderName, 'cognito-idp.')].ProviderName" `
  --output text
```

Make the ID token expose your custom claims (adjust pool/client IDs):

```powershell
.\scripts\cognito-enable-id-token-custom-claims.ps1 `
  -UserPoolId 'us-east-1_XXXXXXXXX' `
  -ClientId '<app-client-id>' `
  -CustomClaimNames @('custom:department','custom:tenant_id','custom:roles')
```

Map claims → STS principal tags (tag keys **`department`**, **`tenant_id`**, **`roles`** used in IAM):

```powershell
.\scripts\cognito-set-principal-tag-map.ps1 `
  -IdentityPoolId $IdentityPoolId `
  -DiscoverProvider `
  -PrincipalTagToClaimMap @{
      department = 'custom:department'
      tenant_id  = 'custom:tenant_id'
      roles      = 'custom:roles'
  }
```

Equivalent raw CLI:

```powershell
$ProviderName = '<paste-provider-name-from-describe-output>'

aws cognito-identity set-principal-tag-attribute-map `
  --identity-pool-id $IdentityPoolId `
  --identity-provider-name $ProviderName `
  --no-use-defaults `
  --principal-tags department=custom:department,tenant_id=custom:tenant_id,roles=custom:roles
```

If PowerShell mangles **`--principal-tags`**, copy the CLI input file pattern from `principal-tag-attribute-map.json` or run:

```powershell
aws cognito-identity set-principal-tag-attribute-map --cli-input-json "file:///D:/Github/carwashapp/principal-tag-attribute-map.json"
```

(Edit `IdentityPoolId`, `IdentityProviderName`, and `PrincipalTags` in that file.)

## IAM policy sketch (prefix per tenant folder)

Assume objects live under `s3://YOUR_BUCKET/$tenant_id/…` **and keys include that tenant prefix**:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "ObjectsUnderTenantPrefix",
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
      "Resource": "arn:aws:s3:::YOUR_BUCKET/${aws:PrincipalTag/tenant_id}/*"
    }
  ]
}
```

`ListBucket` with prefix conditions is awkward in pure IAM templates; apps often rely on constrained object ARNs plus known key layout, or they list under a delimiter your API controls.

Add extra `Condition` keys (roles/department strings) via `aws:PrincipalTag/roles`, `aws:PrincipalTag/department` when you expose them as STS tags (`PrincipalTags.roles`, etc.).

## Verify

After sign-in → Identity Pool credentials, inspect whether tags exist on assumed role/session (IAM policy simulator / CloudTrail STS if enabled / app-side temporary credentials metadata if you log it securely).
