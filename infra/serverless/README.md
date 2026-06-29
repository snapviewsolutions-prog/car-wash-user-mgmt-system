# Per-client serverless stack

One **SAM stack per client** in the client's AWS account. Replaces the Docker/VM client API path for production.

Full architecture: [`../../docs/serverless/README.md`](../../docs/serverless/README.md).

---

## Prerequisites

- AWS CLI v2 + [SAM CLI](https://docs.aws.amazon.com/serverless-application-model/latest/developerguide/install-sam-cli.html)
- Node.js 20+
- Client AWS account credentials (SSO profile recommended)
- SSM `/carwash/discovery/jwt-secret` in platform account (must match enrollment JWT)
- Platform Discovery stack deployed ([`../discovery/README.md`](../discovery/README.md))

---

## Deploy

```powershell
.\infra\serverless\scripts\deploy-client-stack.ps1 `
  -EnterpriseSlug khalidco `
  -EnterpriseId KhalidCoCarwash `
  -Profile client-prod `
  -Region ap-south-2 `
  -BudgetAlertEmail ops@example.com
```

Add `-Guided` on first deploy in an account.

---

## Seed tenant data

After deploy, seed enterprise + owner user:

```powershell
.\infra\serverless\scripts\seed-enterprise.ps1 `
  -TableName carwash-ops-khalidco-prod `
  -EnterpriseId KhalidCoCarwash `
  -OwnerEmail owner@example.com `
  -OwnerPassword "ChangeMe123!"
```

---

## Wire Discovery

Set `apiBaseUrl` in platform tenant registry to `TenantApiUrl` output:

```powershell
# Platform account
.\infra\discovery\scripts\seed-tenant.ps1 -TableName carwash-tenant-registry-prod
```

---

## Verify

```powershell
$api = "https://{api-id}.execute-api.{region}.amazonaws.com/prod"
curl.exe -sS "$api/health"

curl.exe -sS -X POST "$api/auth/login" -H "Content-Type: application/json" `
  -d "{\"enterpriseId\":\"KhalidCoCarwash\",\"email\":\"owner@example.com\",\"password\":\"ChangeMe123!\"}"
```

---

## Lambdas

| Function | Trigger | Purpose |
|----------|---------|---------|
| `carwash-api-{slug}-prod` | HTTP API `ANY /{proxy+}` | Full REST API |
| `carwash-purge-{slug}-prod` | SQS | Async image retention (7d / 50MB) |
| `carwash-analytics-export-{slug}-prod` | EventBridge cron 23:00 IST (17:30 UTC) | Nightly S3 export for Athena |

---

## Stack parameters

| Parameter | Default | Purpose |
|-----------|---------|---------|
| `EnterpriseSlug` | — | Resource naming (lowercase) |
| `EnterpriseId` | — | Tenant id + Glue partition |
| `CacheTtlSeconds` | `1800` | Server cache (30 min) |
| `SupervisorSyncLimitPerDay` | `20` | Athena sync quota |
| `OwnerSyncLimitPerDay` | `30` | Owner sync quota |
| `BudgetLimitUsd` | `2` | Monthly cost alert (via `ensure-monthly-budget.ps1`, not CloudFormation) |
| `AnalyticsExportSecret` | — | Optional `POST /analytics/export` header secret |

---

## Image upload flow (mobile)

1. `POST /jobs/{jobId}/images/presign`
2. `PUT` bytes to `uploadUrl` (direct to S3)
3. `POST /jobs/{jobId}/images/{imageId}/complete` → async purge via SQS

Legacy `POST /jobs/{jobId}/images` with `contentBase64` still supported.

---

## Cost target

**≤ $2/month per client** at low traffic — budget alarm, 30-min cache, sync quotas, on-demand DynamoDB.

---

## Local build

```powershell
cd infra\serverless
sam build
sam local start-api --env-vars env.local.json
```
