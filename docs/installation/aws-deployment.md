# AWS deployment prerequisites

**Optional** for pure localhost development. **Required** before pointing mobile or web at cloud endpoints or shipping production.

Record account IDs, regions, and ARNs in [`../runbooks/ENVIRONMENTS_AND_SECRETS.md`](../runbooks/ENVIRONMENTS_AND_SECRETS.md).

---

## What provisions what

| Tool | Path | Creates | Does **not** create |
|------|------|---------|---------------------|
| **Terraform** | `infra/terraform/` | Cognito user pool + RBAC groups + app clients; optional S3 media bucket; optional EventBridge retention rule skeleton | Express runtime, RDS |
| **SAM (Discovery)** | `infra/discovery/` | Tenant registry (Lambda + HTTP API + DynamoDB) | Cognito, wash-media S3, main API |
| **SAM (API)** | `infra/api/` | Express API on Lambda + HTTP API | EC2, Cloudflare |
| **Terraform (EC2)** | `infra/ec2/terraform/` | **Deprecated** — legacy t4g.micro host | New deployments should use SAM API |

**Recommended production API:** [serverless-api-deployment.md](serverless-api-deployment.md) — **Lambda + HTTP API**, tenant flags in DynamoDB, **S3-only** recurring cost target.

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

**Region:** pass the same region to Terraform (`-var aws_region=...`) that you use in `packages/api/.env` (`AWS_REGION`, `COGNITO_REGION`). Example: `eu-north-1` with bucket `sv-cw-00000001`. Confirm [Cognito is available](https://docs.aws.amazon.com/general/latest/gr/cognito.html) in your chosen region.

---

## IAM permissions (minimum)

**API EC2 role (Required in prod)** — created by `infra/ec2/terraform`:

- S3: `PutObject`, `GetObject`, `DeleteObject`, tagging on `arn:aws:s3:::BUCKET/*`
- ECR: pull API image
- SSM: Session Manager (no SSH required)

**Terraform operator (Optional — when applying `infra/terraform/` or `infra/ec2/terraform/`):**

- Cognito, S3 bucket, optional EventBridge/Lambda

**SAM deployer (Optional — only when deploying Discovery):**

- CloudFormation, Lambda, API Gateway, DynamoDB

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

| Output | API env (Required when using Cognito) |
|--------|--------------------------------------|
| `cognito_user_pool_id` | `COGNITO_USER_POOL_ID` |
| `cognito_mobile_client_id` | `COGNITO_APP_CLIENT_IDS` |
| `s3_media_bucket` | `AWS_S3_BUCKET` |

**Optional:** `PROVISION_WEBHOOK_SECRET` + post-confirmation Lambda — see [`../USER_ENROLLMENT_AND_RBAC.md`](../USER_ENROLLMENT_AND_RBAC.md).

---

## Discovery API (SAM)

**Optional** for localhost monolith discovery. **Required** for production mobile (runtime tenant resolve).

Use the same `AWS_PROFILE` / SSO session as Terraform when running `sam deploy` and `aws` seed commands.

Full install steps, parameter meanings, and seed field reference: [`../../infra/discovery/README.md`](../../infra/discovery/README.md).

```bash
cd infra/discovery
npm install --prefix lambda/resolveTenant   # esbuild must be in dependencies for sam build
sam build
sam deploy --guided
```

| Deploy parameter | Default | Purpose |
|------------------|---------|---------|
| `StageName` | `prod` | API stage + suffix on `TenantRegistry-*` and `resolveTenant-*` |
| `CorsAllowOrigin` | `*` | CORS origin for `/resolve` (tighten in production) |

Seed tenant (after deploy):

```bash
TABLE=$(aws cloudformation describe-stacks --stack-name carwash-discovery \
  --query "Stacks[0].Outputs[?OutputKey=='TenantRegistryTableName'].OutputValue" --output text)
./scripts/seed-tenant.sh "$TABLE" scripts/sample-tenant.json
```

See [`../ZERO_BUILD_SECRETS_AND_DISCOVERY.md`](../ZERO_BUILD_SECRETS_AND_DISCOVERY.md).

---

## API on EC2 (R4)

**Required** for production mobile + cloud API.

| Step | Doc |
|------|-----|
| Provision EC2 + ECR | [ec2-api-deployment.md § 1](ec2-api-deployment.md#1-provision-ec2--ecr) |
| Secrets → `/opt/carwash/.env` | [ec2-api-deployment.md § 2](ec2-api-deployment.md#2-production-secrets) |
| Build, push, deploy | [ec2-api-deployment.md § 3](ec2-api-deployment.md#3-build-and-deploy-r4) |
| `https://api.<domain>` | [ec2-api-deployment.md § 4](ec2-api-deployment.md#4-https--cloudflare-tunnel-no-alb) |

---

## Data stores and AI (production notes)

| Component | Required? |
|-----------|-----------|
| **S3** wash media | **Required** (prod) |
| **RDS** `DATABASE_URL` | **Optional** — in-memory until migrated |
| **AI jobs** in-process | **Required** HF key on API; no Redis today |
| **SQS** (future) | **Optional** — before multi-instance API scale-out |

See [`../AWS_SNAPVIEW.md`](../AWS_SNAPVIEW.md).

---

## S3 posture

- Block public access (**Required**)
- SSE-KMS per org policy (**Optional**)
- Prefix layout: `carwash/outlets/<outlet_id>/washes/<wash_id>/...` (**Recommended**)
