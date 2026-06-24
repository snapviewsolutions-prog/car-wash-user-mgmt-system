# Serverless API deployment (Lambda + HTTP API)

**Recommended production path** for `@carwash/api`: API Gateway HTTP API → Lambda (Node 20, arm64). **No EC2**, **no Cloudflare Tunnel**, **no Hugging Face or Plate Recognizer** required (tenant flags + stubs).

Prerequisites: [aws-deployment.md](aws-deployment.md) (Terraform Cognito + S3, SAM Discovery).

---

## Architecture

```text
Mobile / Web
     │
     ├──► discovery.<domain>  (SAM — POST /resolve → tenant flags + apiBaseUrl)
     │
     └──► api.<execute-api-url>  (SAM API stack — ANY /{proxy+} → Lambda Express)
                │
                ├── DynamoDB tenant registry (read policy flags by tenantId)
                └── S3 wash media (IAM role on Lambda)
```

| Item | Choice |
|------|--------|
| Compute | Lambda arm64, 1024 MB, 29s timeout |
| Ingress | API Gateway HTTP API (HTTPS by default) |
| AI | **Off by default** — `analyzePlateEnabled` / `analyzeBodyEnabled` in tenant row |
| Images | S3 upload + **7-day retention** after treatment (unchanged) |
| WhatsApp pickup | Device `wa.me` (unchanged) |

Estimated AWS: **S3 + Lambda invocations** (often within free tier for small outlets). No always-on VM.

---

## 1. Deploy discovery (if not done)

See [`infra/discovery/README.md`](../../infra/discovery/README.md). Note `TenantRegistryTableName` output.

---

## 2. Deploy API stack

```bash
cd infra/api
sam build
sam deploy --guided
```

| Parameter | Source |
|-----------|--------|
| `TenantRegistryTableName` | Discovery output `TenantRegistryTableName` |
| `S3BucketName` | Terraform `aws_s3_bucket` name |
| `JwtSecret` / `JwtRefreshSecret` | Secrets Manager or generated |
| `CognitoUserPoolId` / `CognitoRegion` / `CognitoAppClientIds` | Terraform Cognito outputs |

After deploy, copy output **`ApiBaseUrl`** (no trailing slash).

---

## 3. Seed / update tenant row

Update DynamoDB tenant item (same table as discovery), e.g. [`infra/discovery/scripts/sample-tenant.json`](../../infra/discovery/scripts/sample-tenant.json):

```json
{
  "tenantCode": "KHALID-CO-01",
  "tenantId": "tenant-khalid-01",
  "apiBaseUrl": "https://xxxxxxxx.execute-api.ap-south-1.amazonaws.com/prod",
  "cognitoUserPoolId": "...",
  "cognitoClientId": "...",
  "cognitoRegion": "ap-south-1",
  "status": "ACTIVE",
  "analyzePlateEnabled": false,
  "analyzeBodyEnabled": false
}
```

| Field | Notes |
|-------|--------|
| `tenantId` | Must match JWT / provisioned users (`custom:tenant_id` or seeded demo tenant) |
| `analyzePlateEnabled` | `true` only when you wire a real plate provider later |
| `analyzeBodyEnabled` | `true` enables stub body/scratch pipeline (no HF cost today) |

Mobile resolves flags at setup via `POST /resolve`; API enforces the same flags.

---

## 4. Verify

```bash
curl -fsS "https://YOUR_API_BASE/prod/api/v1/health"
```

---

## 5. Mobile

Install app → enter tenant code → discovery returns `apiBaseUrl` + feature flags. No EC2 URL, no Cloudflare.

Offline segment capture queues locally; sync when online (unchanged).

---

## Deprecated path

[ec2-api-deployment.md](ec2-api-deployment.md) is **deprecated** for new deployments. Use this guide instead.
