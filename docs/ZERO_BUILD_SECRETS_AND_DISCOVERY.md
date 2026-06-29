# Zero build-time secrets + serverless Discovery

## Architecture

| Layer | Responsibility |
|-------|----------------|
| **API Gateway** | `POST https://discovery.example.com/prod/discovery/resolve` (custom domain + stage) |
| **Lambda** (`infra/discovery/lambda`) | Validates `enterpriseId`, reads DynamoDB tenant registry |
| **Flutter mobile** | Enterprise ID at setup only; stores `apiBaseUrl` in hardware-backed secure storage |

No tenant API URLs or Cognito IDs are compiled into production APK builds (`PRODUCTION_INSTALL=true`).

## Deploy (`infra/discovery`)

Full operator steps: **[`infra/discovery/README.md`](../infra/discovery/README.md)** and **[`installation/production-sam-deployment.md`](installation/production-sam-deployment.md)**.

```bash
cd infra/discovery/lambda && npm install
cd .. && sam build && sam deploy --guided
```

Create SSM parameter `/carwash/discovery/jwt-secret` before deploy (must match client API `JWT_SECRET` for owner QR enrollment).

Seed DynamoDB (replace table name with stack output `TenantRegistryTableName`):

```powershell
.\infra\discovery\scripts\seed-tenant.ps1 -TableName carwash-tenant-registry-prod
```

```bash
./infra/discovery/scripts/seed-tenant.sh carwash-tenant-registry-prod
```

Map custom domain (e.g. `discovery.carwashplatform.com`) to the HTTP API stage (Route53 + ACM).

## API contract (SAM and Dart monolith)

| Path | Method | Body |
|------|--------|------|
| `/discovery/activate` | POST | `{ enterpriseId, installCode? }` |
| `/discovery/resolve` | POST | `{ enterpriseId }` |
| `/discovery/verify-enrollment` | POST | `{ token }` |

The Flutter client always calls these paths. SAM and `apps/api_server` expose the same routes.

## Mobile flow

1. Cold start → check secure storage for activation
2. Missing → **Install**: enterprise ID + install code, or owner QR
3. `POST {DISCOVERY_BASE_URL}/discovery/activate` or `/discovery/resolve`
4. Persist `apiBaseUrl` + enterprise metadata in secure storage
5. **App lock** → biometric / PIN before session tokens are released
6. Main app uses decrypted `apiBaseUrl` only in memory

### Emulator + SAM local

1. `cd infra/discovery && sam build && sam local start-api`
2. Dev build: discovery URL `http://10.0.2.2:3000` (Android emulator → host)
3. Seed `demo-enterprise` with `apiBaseUrl` pointing at your local Dart API (`http://10.0.2.2:8080`)

## Monolith fallback (local dev)

`apps/api_server` mounts the same handlers under `/discovery/*` on Postgres `enterprises` table. **Production mobile uses the SAM stack**, not the monolith, for discovery.
