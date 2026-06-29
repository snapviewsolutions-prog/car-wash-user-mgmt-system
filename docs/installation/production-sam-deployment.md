# Production deployment — Discovery SAM and client workload

Production-only runbook for operators. Localhost, `sam local`, and dev Docker presets are out of scope.

## Architecture overview

| Layer | Account | Tool | Path |
|-------|---------|------|------|
| **Discovery** (tenant activation / resolve) | Platform (SnapView) | AWS SAM | `infra/discovery/` |
| **Client API** (tenant workload) | Per-client AWS | AWS SAM (serverless) | `infra/serverless/` |
| **Client API (legacy)** | Per-client VM | Docker Compose | `infra/docker/` |

Discovery holds one DynamoDB row per enterprise (`enterpriseId` → `apiBaseUrl`, license fields). Mobile apps call Discovery first, then talk to the client API URL returned in the activation payload.

```mermaid
flowchart LR
  Mobile -->|POST /discovery/activate or /discovery/resolve| DiscoverySAM
  DiscoverySAM --> TenantRegistry[(DynamoDB)]
  Mobile -->|HTTPS| ClientAPI[Client API SAM]
  ClientAPI --> DynamoDB[(DynamoDB)]
  ClientAPI --> S3[(S3 media + analytics)]
```

---

# Part 1 — Discovery SAM (platform account)

Standalone guide for the serverless discovery stack in `infra/discovery/`.

## 1.1 Prerequisites

| Requirement | Notes |
|-------------|-------|
| AWS account (platform / prod) | Dedicated prod account recommended |
| IAM permissions | CloudFormation, Lambda, API Gateway HTTP API, DynamoDB, SSM Parameter Store |
| AWS CLI v2 + SAM CLI | [Install SAM CLI](https://docs.aws.amazon.com/serverless-application-model/latest/developerguide/install-sam-cli.html) |
| Node.js 20+ | Lambda dependencies |
| Operator SSO profile | Example: `prod-sso` |

Authenticate and confirm account:

```powershell
aws sso login --profile prod-sso-carwash
$env:AWS_PROFILE = "prod-sso"
aws sts get-caller-identity
```

Record account ID and region in your internal runbook ([`../runbooks/ENVIRONMENTS_AND_SECRETS.md`](../runbooks/ENVIRONMENTS_AND_SECRETS.md)).

## 1.2 Create JWT secret (SSM)

Discovery verifies owner QR enrollment tokens with HMAC-SHA256. The same secret **must** match `JWT_SECRET` on every client API that issues enrollment tokens.

Generate a strong secret (example):

```powershell
$bytes = New-Object byte[] 48
[System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$jwtSecret = [Convert]::ToBase64String($bytes)
```

Store in SSM (name is fixed in `template.yaml`):

```powershell
aws ssm put-parameter `
  --name "/carwash/discovery/jwt-secret" `
  --type "SecureString" `
  --value $jwtSecret `
  --overwrite
```

Share `JWT_SECRET` with client API operators through your secrets channel (Secrets Manager on the client VM, not email).

## 1.3 Install Lambda dependencies

From repo root:

```powershell
cd infra\discovery\lambda
npm install
cd ..
```

## 1.4 Build the SAM application

```powershell
cd infra\discovery
sam build
```

Expected: build artifact for `ActivateFunction` (handler `index.handler`, Node.js 20).

## 1.5 Deploy to production

### First deploy (guided)

```powershell
sam deploy --guided
```

Suggested answers for **production**:

| Prompt | Production value |
|--------|------------------|
| Stack name | `carwash-discovery-prod` |
| AWS Region | e.g. `eu-north-1` (must match SSM parameter region) |
| Parameter `Stage` | `prod` |
| Confirm changes | `Y` |
| Allow SAM CLI IAM role creation | `Y` |
| Save arguments to `samconfig.toml` | `Y` |

### Subsequent deploys

```powershell
sam deploy
```

## 1.6 Capture stack outputs

```powershell
aws cloudformation describe-stacks `
  --stack-name carwash-discovery-prod `
  --query "Stacks[0].Outputs" `
  --output table
```

| Output | Use |
|--------|-----|
| `DiscoveryApiUrl` | Base URL, e.g. `https://{api-id}.execute-api.{region}.amazonaws.com/prod` |
| `TenantRegistryTableName` | e.g. `carwash-tenant-registry-prod` |

## 1.7 Custom domain (recommended for production mobile)

1. Request or import an ACM certificate in the **same region** as the HTTP API (e.g. `discovery.carwashplatform.com`).
2. In API Gateway → your HTTP API → Custom domain names → create domain and map to stage `prod`.
3. Create a Route53 alias record pointing to the API Gateway domain.
4. Production mobile build uses this URL as `DISCOVERY_BASE_URL` (see [apk-generation.md](apk-generation.md)).

Verify TLS:

```powershell
curl.exe -sS -o NUL -w "%{http_code}" https://discovery.carwashplatform.com/prod/resolve
```

(Expect `400` or `403` without a body — confirms routing, not business logic.)

## 1.8 Provision a tenant row (DynamoDB)

Each client enterprise needs one item in `carwash-tenant-registry-prod`.

### Generate install code hash

The plaintext install code is shown once to the client IT contact. Store only the bcrypt hash in DynamoDB.

From `infra/discovery/lambda` (bcryptjs already installed):

```powershell
node infra\discovery\scripts\hash-install-code.js "CLIENT-INSTALL-CODE-2026"
```

### Edit tenant JSON

Copy `infra/discovery/sample-tenant.json` and set:

| Field | Description |
|-------|-------------|
| `enterpriseId` | Unique slug, e.g. `acme-carwash` |
| `name` | Display name |
| `apiBaseUrl` | Client production API HTTPS URL (no trailing slash), e.g. `https://api.acme.example.com` |
| `awsAccountId` | Client AWS account ID (billing / audit) |
| `themePreset` | e.g. `golden_premium` |
| `subscriptionPlan` | `trial` or `annual` |
| `subscriptionStatus` | `active` for go-live |
| `subscriptionExpiresAt` | ISO-8601 UTC |
| `installCodeHash` | bcrypt hash from step above |

Do **not** set `activatedAt` on first provision (activation happens on first mobile `POST /discovery/activate`).

### Put item

```powershell
.\infra\discovery\scripts\seed-tenant.ps1 `
  -TableName carwash-tenant-registry-prod `
  -ItemFile infra\discovery\sample-tenant.json
```

Or with raw AWS CLI:

```powershell
aws dynamodb put-item `
  --table-name carwash-tenant-registry-prod `
  --item file://infra/discovery/sample-tenant.json
```

## 1.9 Verify Discovery endpoints

Replace `{BASE}` with `DiscoveryApiUrl` or custom domain including stage (e.g. `https://discovery.carwashplatform.com/prod`).

Use the DynamoDB **`enterpriseId`** slug (e.g. `KhalidCoCarwash` in [`sample-tenant.json`](../../infra/discovery/sample-tenant.json)), not the display **`name`** (e.g. `Khalide & Co`). Using the display name returns `ENTERPRISE_NOT_FOUND`.

On Windows PowerShell, `curl` is an alias for `Invoke-WebRequest`, which does not accept `-H` / `-d` like Unix curl. Inline JSON bodies are also mangled (quotes stripped), which yields `Invalid JSON body`. Prefer **`Invoke-RestMethod`**:

```powershell
$base = "https://discovery.carwashplatform.com/prod"

# Activate (first-time)
Invoke-RestMethod -Uri "$base/discovery/activate" -Method POST `
  -ContentType "application/json" `
  -Body '{"enterpriseId":"acme-carwash","installCode":"CLIENT-INSTALL-CODE-2026"}'

# Resolve (after activation)
Invoke-RestMethod -Uri "$base/discovery/resolve" -Method POST `
  -ContentType "application/json" `
  -Body '{"enterpriseId":"acme-carwash"}'
```

If you need **`curl.exe`**, write the body to a file (reliable on Windows) or use `--%` so PowerShell stops parsing arguments:

```powershell
$base = "https://discovery.carwashplatform.com/prod"

@'
{"enterpriseId":"acme-carwash","installCode":"CLIENT-INSTALL-CODE-2026"}
'@ | Set-Content -Path "$env:TEMP\activate.json" -NoNewline -Encoding utf8

curl.exe -sS -X POST "$base/discovery/activate" `
  -H "Content-Type: application/json" `
  -d "@$env:TEMP\activate.json"
```

```powershell
curl.exe --% -sS -X POST https://discovery.carwashplatform.com/prod/discovery/activate -H "Content-Type: application/json" -d "{\"enterpriseId\":\"acme-carwash\",\"installCode\":\"CLIENT-INSTALL-CODE-2026\"}"
```

Expected resolve payload fields: `enterpriseId`, `name`, `apiBaseUrl`, `themePreset`, `subscription`, `awsAccountId`.

| Path | Method | Purpose |
|------|--------|---------|
| `/discovery/activate` | POST | First device: `{ enterpriseId, installCode }` |
| `/discovery/resolve` | POST | Additional devices: `{ enterpriseId }` |
| `/discovery/verify-enrollment` | POST | Owner QR: `{ token }` |

## 1.10 Production mobile wiring

Build the field APK with discovery URL baked in (no dev presets):

```powershell
.\scripts\flutter-build-release-apk.ps1 `
  -ProductionInstall `
  -DiscoveryBaseUrl "https://discovery.carwashplatform.com/prod"
```

Operators distribute the APK; installers use **First setup** (enterprise ID + install code) or **Connect device** (owner QR / enterprise ID).

SAM and the Dart API monolith expose the same `/discovery/*` paths — the Flutter client works against both without configuration changes.

## 1.11 Discovery production checklist

- [ ] SSM `/carwash/discovery/jwt-secret` created
- [ ] `sam build` && `sam deploy` succeeded
- [ ] Custom domain + ACM valid
- [ ] Tenant row seeded with correct `apiBaseUrl` and `installCodeHash`
- [ ] `POST /discovery/activate` and `POST /discovery/resolve` verified with `Invoke-RestMethod` or `curl.exe`
- [ ] `JWT_SECRET` on client API matches SSM discovery JWT secret
- [ ] Production APK built with `-ProductionInstall` and correct `DISCOVERY_BASE_URL`

---

# Part 2 — Client production deployment (serverless)

**Recommended.** One SAM stack per client in the client's AWS account. Phase 0 provisions infrastructure; API Lambdas roll out in Phases 1–4.

## 2S.1 Deploy client stack

```powershell
.\infra\serverless\scripts\deploy-client-stack.ps1 `
  -EnterpriseSlug khalidco `
  -EnterpriseId KhalidCoCarwash `
  -Profile client-prod `
  -Region ap-south-2 `
  -BudgetAlertEmail ops@example.com
```

Add `-Guided` on first deploy. Full checklist: [`../serverless/DEPLOYMENT.md`](../serverless/DEPLOYMENT.md).

Seed enterprise after deploy:

```powershell
.\infra\serverless\scripts\seed-enterprise.ps1 `
  -TableName carwash-ops-khalidco-prod `
  -EnterpriseId KhalidCoCarwash
```

## 2S.2 Capture outputs and wire Discovery

```powershell
aws cloudformation describe-stacks `
  --stack-name carwash-khalidco-prod `
  --query "Stacks[0].Outputs" `
  --output table
```

Set `apiBaseUrl` in the platform tenant registry to `TenantApiUrl` (include stage path, e.g. `.../prod`).

```powershell
# Platform account
.\infra\discovery\scripts\seed-tenant.ps1 -TableName carwash-tenant-registry-prod
```

## 2S.3 Verify

```powershell
$api = "https://{api-id}.execute-api.{region}.amazonaws.com/prod"
curl.exe -sS "$api/health"
```

Phase 0 returns `{"status":"ok","runtime":"serverless","database":"connected"}`. Auth, CRUD, images, and analytics are live on the serverless stack.

See [`../../infra/serverless/README.md`](../../infra/serverless/README.md) and [`../serverless/README.md`](../serverless/README.md).

---

# Part 2 — Client production deployment (tenant API workload) — legacy VM

Standalone guide for deploying one client’s API stack on a **Linux VM** (legacy). Prefer **Part 2 serverless** above for new deployments.

## 2.1 Prerequisites

| Requirement | Notes |
|-------------|-------|
| Linux VM (Ubuntu 22.04+ recommended) | 2 vCPU, 4 GB RAM minimum for Postgres + API + MinIO |
| Docker Engine + Compose v2 | Install from Docker official packages |
| Public DNS name | e.g. `api.acme.example.com` |
| Client AWS account (optional) | For managed S3 via Terraform |
| Outbound HTTPS | TLS cert via Caddy (Let’s Encrypt) or corporate proxy |

## 2.2 Optional — Terraform in client AWS account

Run from an operator workstation with client account credentials.

```powershell
$env:AWS_PROFILE = "client-acme-prod"
cd infra\terraform
terraform init
terraform plan -out=tfplan -var aws_region=eu-north-1 -var s3_bucket_name=sv-cw-acme-prod
terraform apply tfplan
```

Wire outputs into the API environment (step 2.4):

| Terraform output | API env variable |
|------------------|------------------|
| `s3_media_bucket` | `S3_BUCKET` |
| `cognito_user_pool_id` | Cognito config when enabled |

See [`../../infra/terraform/README.md`](../../infra/terraform/README.md).

For S3-native storage on AWS (instead of MinIO on VM), set `STORAGE_BACKEND=aws` and configure IAM role or keys per [`../AWS_SNAPVIEW.md`](../AWS_SNAPVIEW.md).

## 2.3 Prepare the production host

```bash
# On the client VM
sudo apt-get update && sudo apt-get install -y git
sudo mkdir -p /opt/carwash && sudo chown $USER:$USER /opt/carwash
cd /opt/carwash
git clone https://github.com/YOUR_ORG/carwashapp.git .
```

## 2.4 Configure production secrets

```bash
cd /opt/carwash/infra/docker
cp .env.prod.example .env
chmod 600 .env
```

Edit `.env` — **required** values:

| Variable | Production guidance |
|----------|---------------------|
| `POSTGRES_PASSWORD` | Strong random password |
| `JWT_SECRET` | **Must match** SSM `/carwash/discovery/jwt-secret` |
| `JWT_REFRESH_SECRET` | Independent strong secret |
| `MINIO_ROOT_PASSWORD` | Strong password (if using MinIO on VM) |
| `STORAGE_BACKEND` | `local` (MinIO on VM) or `aws` (managed S3) |
| `S3_BUCKET` | Bucket name when `STORAGE_BACKEND=aws` |
| `API_PORT` | `8080` unless proxied |

Generate secrets (example on Linux):

```bash
openssl rand -base64 48
```

## 2.5 Start the production stack

Without TLS (smoke test only — not for public production):

```bash
cd /opt/carwash/infra/docker
docker compose -f docker-compose.prod.yml up -d --build
```

With TLS (recommended):

```bash
# Set API_DOMAIN and API_EMAIL in .env first
docker compose -f docker-compose.prod.yml --profile tls up -d --build
```

Caddy terminates HTTPS and proxies to `api_server:8080` per [`../../infra/docker/Caddyfile`](../../infra/docker/Caddyfile).

## 2.6 Verify the client API

```bash
curl -sS https://api.acme.example.com/health
```

Expected: `{"status":"ok"}` (or equivalent from `apps/api_server`).

Confirm discovery integration on the same host:

```bash
curl -sS -X POST https://api.acme.example.com/discovery/resolve \
  -H "Content-Type: application/json" \
  -d '{"enterpriseId":"acme-carwash"}'
```

(Works when the enterprise row exists in the API database — migrations seed `demo-enterprise` only; production clients need their enterprise inserted via migrations or admin tooling.)

## 2.7 Point Discovery at this client

Update the DynamoDB tenant item (platform account) so `apiBaseUrl` matches the live HTTPS URL:

```powershell
$env:AWS_PROFILE = "prod-sso"
aws dynamodb update-item `
  --table-name carwash-tenant-registry-prod `
  --key '{"enterpriseId":{"S":"acme-carwash"}}' `
  --update-expression "SET apiBaseUrl = :url" `
  --expression-attribute-values '{":url":{"S":"https://api.acme.example.com"}}'
```

Re-run Discovery `POST /resolve` and confirm `apiBaseUrl` in the JSON response.

## 2.8 Production schedules

On the client VM, schedule retention and analytics (Linux cron):

```cron
0 3 * * 0 cd /opt/carwash/apps/api_server && dart run bin/retention_purge.dart >> /var/log/carwash-retention.log 2>&1
0 2 * * * cd /opt/carwash/apps/api_server && dart run bin/analytics_export.dart >> /var/log/carwash-analytics.log 2>&1
```

See [`../../apps/api_server/README.md`](../../apps/api_server/README.md).

## 2.9 Client production checklist

- [ ] VM hardened (SSH keys, firewall: 80/443 only public)
- [ ] `.env` secrets set; `JWT_SECRET` aligned with Discovery SSM
- [ ] `docker compose -f docker-compose.prod.yml --profile tls up -d` healthy
- [ ] `GET /health` returns OK over HTTPS
- [ ] Discovery tenant row `apiBaseUrl` updated
- [ ] End-to-end: production APK → activate → login → queue smoke test ([`../SmokeTestProcedure.md`](../SmokeTestProcedure.md))
- [ ] Backup strategy for Postgres volume `carwash_pg_prod`

---

## Related docs

| Doc | Topic |
|-----|-------|
| [apk-generation.md](apk-generation.md) | Production vs developer APK builds |
| [aws-deployment.md](aws-deployment.md) | AWS operator credentials and Terraform overview |
| [setup-and-configure.md](setup-and-configure.md) | Install-time configuration model |
| [`../../infra/discovery/README.md`](../../infra/discovery/README.md) | Discovery stack quick reference |
| [`../ZERO_BUILD_SECRETS_AND_DISCOVERY.md`](../ZERO_BUILD_SECRETS_AND_DISCOVERY.md) | Zero build-time secrets architecture |
