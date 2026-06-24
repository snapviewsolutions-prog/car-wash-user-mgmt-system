# Terraform — Cognito + S3 (Phase 1 skeleton)

Provisioning **managed AWS services** for the car-wash stack — **not** the Express API host (see [`../ec2/README.md`](../ec2/README.md)).

| Resource | File | Notes |
|----------|------|--------|
| Cognito user pool, RBAC groups, mobile + web clients | `cognito.tf` | Custom attrs: `tenant_id`, `organization_id`, `outlet_id`, `customer_id` |
| S3 media bucket (optional) | `s3.tf` | Set `-var s3_bucket_name=...` (globally unique) |
| Retention schedule rule (optional) | `retention_scheduler.tf` | `retention_schedule_enabled = true`; wire Lambda/API target in ops |
| Post-confirmation hook | `lambda_provision.tf` | Skeleton only — configure Lambda + pool trigger when API URL is ready |

Installation guide (credentials, serverless split, regions): [`docs/installation/aws-deployment.md`](../../docs/installation/aws-deployment.md).

## Credentials before `plan` / `apply`

Terraform uses the AWS provider SDK. **SSO profile required** in most setups:

```powershell
aws sso login --profile dev-sso
$env:AWS_PROFILE = "dev-sso"
aws sts get-caller-identity
```

If the CLI works on `[default]` via `login_session` but Terraform reports `No valid credential sources found` or `ec2imds`, set `AWS_PROFILE` to your SSO profile or export credentials — see aws-deployment doc.

From this directory (`infra/terraform/`):

```bash
terraform init
```

**Plan and apply**

| Step | Command |
|------|---------|
| Review changes | `terraform plan -var aws_region=eu-north-1 -var s3_bucket_name=your-globally-unique-bucket` |
| Apply (local) | `terraform apply -var aws_region=eu-north-1 -var s3_bucket_name=your-globally-unique-bucket` |
| Apply (exact saved plan) | `terraform plan -out=tfplan -var …` then `terraform apply tfplan` |

If plan ends with *You didn't use the -out option…*, that is normal for Option A. Use `-out=tfplan` when the apply must match the reviewed plan (CI/production).

Do not commit `tfplan` (add to `.gitignore` if needed).

Wire outputs into the API environment:

| Output | Env var |
|--------|---------|
| `cognito_user_pool_id` | `COGNITO_USER_POOL_ID` |
| `cognito_mobile_client_id` | `COGNITO_APP_CLIENT_IDS` (comma-separated if multiple ids) |

The API derives the JWKS issuer as `https://cognito-idp.<COGNITO_REGION>.amazonaws.com/<COGNITO_USER_POOL_ID>`.

## Retention scheduler (Phase 8.3)

Set `retention_schedule_enabled = true` and `retention_api_base` in Terraform, then attach an HTTP/Lambda target to `retention_schedule_rule_arn` that POSTs:

```
POST {retention_api_base}/api/v1/retention/reconcile
X-Retention-Scheduler-Secret: <same as API RETENTION_SCHEDULER_SECRET>
```

See `retention_scheduler.tf` and ADR [`docs/adr/0002-retention-policy-dsl.md`](../../docs/adr/0002-retention-policy-dsl.md).
