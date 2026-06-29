# AWS deployment prerequisites

**Optional** for pure localhost development. **Required** before pointing mobile or web at cloud endpoints or shipping production.

Record account IDs, regions, and ARNs in [`../runbooks/ENVIRONMENTS_AND_SECRETS.md`](../runbooks/ENVIRONMENTS_AND_SECRETS.md).

---

## What provisions what

| Tool | Path | Creates | Does **not** create |
|------|------|---------|---------------------|
| **Terraform** | `infra/terraform/` | Cognito user pool + RBAC groups + app clients; optional S3 media/analytics buckets; optional Glue catalog for Athena | API runtime, Postgres |
| **SAM (Discovery)** | `infra/discovery/` | Tenant registry (Lambda + HTTP API + DynamoDB) | Cognito, wash-media S3, client API |
| **SAM (Client API)** | `infra/serverless/` | **Per-client** serverless stack: DynamoDB, S3, Glue/Athena, cache, sync quota, tenant HTTP API | Platform discovery |
| **Docker Compose** | `infra/docker/` | Client API + Postgres + MinIO (+ optional Caddy TLS) on a Linux VM — **legacy path** | Platform discovery |

**Production client API (new):** One SAM stack per client — see [`../serverless/PHASE0.md`](../serverless/PHASE0.md) and [`../../infra/serverless/README.md`](../../infra/serverless/README.md).

**Production client API (legacy):** Docker Compose on a per-client VM — see [`production-sam-deployment.md`](production-sam-deployment.md) Part 2.

**Production discovery:** SAM in the platform account — see [`production-sam-deployment.md`](production-sam-deployment.md) Part 1.

Skipping Terraform is fine for localhost; you can create Cognito/S3 in the console instead.

---

## AWS account and access

| Item | Required? |
|------|-----------|
| AWS account (dev/staging/prod) | **Required** (cloud) |
| IAM operator access (SSO or access keys) | **Required** (operators running Terraform/SAM CLI) |
| IAM **instance role** on API EC2 (no static keys on server) | **Required** (prod runtime) |
| Consistent `AWS_REGION` | **Required** (cloud) |

### Operator credentials (Terraform and SAM CLI)

`terraform plan` / `apply` and `sam deploy` call AWS APIs from **your laptop or CI**. They need credentials the AWS SDK understands.

**SSO (recommended):** use a named profile (for example `dev-sso` in `~/.aws/config`), not an implicit default that only works in the AWS CLI.

```powershell
# PowerShell — same shell as terraform
aws sso login --profile dev-sso
$env:AWS_PROFILE = "dev-sso"
aws sts get-caller-identity
```

```bash
# bash
aws sso login --profile dev-sso
export AWS_PROFILE=dev-sso
aws sts get-caller-identity
```

Expect an **assumed-role** ARN (for example `...:assumed-role/AWSReservedSSO_.../your-user`). If that works, Terraform should authenticate.

**Persist profile (optional):** set user env `AWS_PROFILE=dev-sso` so IDE terminals pick it up.

**`login_session` on `[default]`:** newer AWS CLI versions can store a `login_session` on the default profile. The CLI may work while **Terraform fails** with `No valid credential sources found` / `ec2imds` (SDK tried instance metadata on your PC). Fix: set `AWS_PROFILE` to an SSO profile as above, or export keys:

```powershell
aws configure export-credentials --profile dev-sso --format env-no-export
# Set AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_SESSION_TOKEN in this shell
```

**Static keys:** `aws configure` (or `~/.aws/credentials`) also works for operators; avoid long-lived keys on production API tasks (use IAM roles there).

**Region:** pass the same region to Terraform (`-var aws_region=...`) that you use in `apps/api_server` env (`AWS_REGION`). Example: `eu-north-1` with bucket `sv-cw-00000001`. Confirm [Cognito is available](https://docs.aws.amazon.com/general/latest/gr/cognito.html) in your chosen region.

---

## IAM permissions (minimum)

**Client API VM (Docker host)** — instance profile or env-based credentials when `STORAGE_BACKEND=aws`:

- S3: `PutObject`, `GetObject`, `DeleteObject`, tagging on `arn:aws:s3:::BUCKET/*`

**Terraform operator** (when applying `infra/terraform/`):

- Cognito, S3 bucket, optional Glue catalog, EventBridge

**SAM deployer** (when deploying Discovery):

- CloudFormation, Lambda, API Gateway, DynamoDB, SSM read for JWT secret

---

## Terraform — Cognito + S3

**Optional** locally; **Required** for managed Cognito/S3 in AWS (unless you create those resources manually).

Authenticate first — see [Operator credentials](#operator-credentials-terraform-and-sam-cli).

```bash
cd infra/terraform
terraform init
```

Replace region and bucket in the examples below. `s3_bucket_name` must be globally unique; omit it (empty default) to skip creating the bucket in Terraform and use an existing bucket name in API env only.

### Plan and apply

**Option A — local / staging (simplest):** plan, review, then apply with the same variables. Terraform may show:

> Note: You didn't use the -out option to save this plan…

That is **informational, not an error**. `terraform apply` will re-plan and ask for confirmation (`yes`) before making changes.

```bash
terraform plan -var aws_region=eu-north-1 -var s3_bucket_name=sv-cw-00000001
terraform apply -var aws_region=eu-north-1 -var s3_bucket_name=sv-cw-00000001
```

**Option B — saved plan (recommended for production or CI):** write the approved plan to a file, then apply exactly that plan.

```bash
terraform plan -out=tfplan -var aws_region=eu-north-1 -var s3_bucket_name=sv-cw-00000001
terraform apply tfplan
```

`tfplan` is a local binary plan artifact — do not commit it. Delete after a successful apply if you like.

| Approach | When to use |
|----------|-------------|
| `plan` then `apply -var …` | Solo dev, apply immediately after reviewing the plan |
| `plan -out=tfplan` then `apply tfplan` | Delayed apply, peer review, or pipeline jobs that must match an approved plan |

PowerShell (same flow, set profile first):

```powershell
cd infra\terraform
terraform init
terraform plan -out=tfplan -var aws_region=eu-north-1 -var s3_bucket_name=sv-cw-00000001
terraform apply tfplan
```

More detail: [`../../infra/terraform/README.md`](../../infra/terraform/README.md).

| Output | API env (`apps/api_server/.env` or `infra/docker/.env`) |
|--------|----------------------------------------------------------|
| `cognito_user_pool_id` | Cognito config when enabled |
| `s3_media_bucket` | `S3_BUCKET` when `STORAGE_BACKEND=aws` |

**Optional:** `PROVISION_WEBHOOK_SECRET` + post-confirmation Lambda — see [`../USER_ENROLLMENT_AND_RBAC.md`](../USER_ENROLLMENT_AND_RBAC.md).

---

## Discovery API (SAM)

**Optional** for localhost monolith discovery. **Required** for production mobile (runtime tenant resolve).

Use the same `AWS_PROFILE` / SSO session as Terraform when running `sam deploy` and `aws` seed commands.

Full install steps: [`../../infra/discovery/README.md`](../../infra/discovery/README.md) and [`production-sam-deployment.md`](production-sam-deployment.md).

```bash
cd infra/discovery/lambda && npm install && npm test
cd .. && sam build && sam deploy --guided
```

| Deploy parameter | Default | Purpose |
|------------------|---------|---------|
| `Stage` | `prod` | API stage suffix + `carwash-tenant-registry-{Stage}` table name |

Seed tenant (after deploy):

```powershell
$TABLE = aws cloudformation describe-stacks --stack-name carwash-discovery-prod `
  --query "Stacks[0].Outputs[?OutputKey=='TenantRegistryTableName'].OutputValue" --output text
.\infra\discovery\scripts\seed-tenant.ps1 -TableName $TABLE
```

See [`../ZERO_BUILD_SECRETS_AND_DISCOVERY.md`](../ZERO_BUILD_SECRETS_AND_DISCOVERY.md).

---

## Client API (serverless — recommended)

**One SAM stack per client** in the client's AWS account. Phase 0+ infrastructure lives in `infra/serverless/`.

```powershell
.\infra\serverless\scripts\deploy-client-stack.ps1 `
  -EnterpriseSlug khalidco `
  -EnterpriseId KhalidCoCarwash `
  -Profile client-prod `
  -BudgetAlertEmail ops@example.com
```

| Step | Doc |
|------|-----|
| Deploy per-client stack | [`../serverless/PHASE0.md`](../serverless/PHASE0.md) |
| Architecture + phases | [`../serverless/README.md`](../serverless/README.md) |
| Wire `apiBaseUrl` in Discovery | [`../../infra/serverless/README.md`](../../infra/serverless/README.md) |

Target cost: **≤ $2/month per client account** (budget alarm included when email is set).

---

## Client API (Docker VM — legacy)

Legacy path until serverless migration Phase 5 completes.

| Step | Doc |
|------|-----|
| VM + Docker Compose | [production-sam-deployment.md § Part 2](production-sam-deployment.md#part-2--client-production-deployment-tenant-api-workload-legacy-vm) |
| Secrets → `infra/docker/.env` | Same doc § 2.4 |
| Optional client AWS (S3/Cognito) | [`../../infra/terraform/README.md`](../../infra/terraform/README.md) |

---

## Data stores and AI (production notes)

| Component | Required? |
|-----------|-----------|
| **S3** wash media | **Required** (prod) — created by `infra/serverless/` per client |
| **DynamoDB** | **Required** (serverless client API) — ops + cache + sync quota tables |
| **RDS** `DATABASE_URL` | **Legacy VM path only** (`apps/api_server`) |
| **AI jobs** in-process | **Required** HF key on API; no Redis today |
| **SQS** (future) | **Optional** — before multi-instance API scale-out |

See [`../AWS_SNAPVIEW.md`](../AWS_SNAPVIEW.md).

---

## S3 posture

- Block public access (**Required**)
- SSE-KMS per org policy (**Optional**)
- Prefix layout: `carwash/outlets/<outlet_id>/washes/<wash_id>/...` (**Recommended**)
