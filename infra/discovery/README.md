# SnapView discovery stack

Serverless tenant activation for production. Local development uses the Dart API
fallback at `POST /discovery/*` on `apps/api_server` (no AWS cost).

## Prerequisites

- AWS CLI + [SAM CLI](https://docs.aws.amazon.com/serverless-application-model/latest/developerguide/install-sam-cli.html)
- Node.js 20+
- SSM parameter `/carwash/discovery/jwt-secret` (SecureString) — **must match** client API `JWT_SECRET` for owner QR enrollment. The Lambda reads this at runtime (not from a plain env var).

## Deploy (production)

```bash
cd infra/discovery/lambda && npm install && npm test
cd .. && sam build && sam deploy --guided
```

Suggested stack name: `carwash-discovery-prod`. Parameter `Stage`: `prod`.

Capture outputs:

```bash
aws cloudformation describe-stacks --stack-name carwash-discovery-prod \
  --query "Stacks[0].Outputs" --output table
```

## Seed tenant row

Generate install-code hash:

```bash
node scripts/hash-install-code.js "CLIENT-INSTALL-CODE-2026"
```

Put the hash in `installCodeHash` in your tenant JSON, then seed:

```powershell
.\scripts\seed-tenant.ps1 -TableName carwash-tenant-registry-prod
```

```bash
chmod +x scripts/seed-tenant.sh
./scripts/seed-tenant.sh carwash-tenant-registry-prod sample-tenant.json
```

See `sample-tenant.json` for the DynamoDB item shape. One `awsAccountId` per `enterpriseId`.

## Endpoints

Base URL example: `https://{api-id}.execute-api.{region}.amazonaws.com/prod`

| Path | Purpose |
|------|---------|
| `POST /discovery/activate` | First-time: `{ enterpriseId, installCode }` |
| `POST /discovery/resolve` | Already activated: `{ enterpriseId }` |
| `POST /discovery/verify-enrollment` | Owner QR: `{ token }` |

## Mobile build

```powershell
.\scripts\flutter-build-release-apk.ps1 `
  -ProductionInstall `
  -DiscoveryBaseUrl "https://discovery.example.com/prod"
```

`DISCOVERY_BASE_URL` must include the API Gateway stage path (e.g. `/prod`) when not using a bare custom-domain mapping.

## Tests

```bash
cd lambda && npm test
```

## Local API (SAM)

```bash
sam build && sam local start-api
# POST http://127.0.0.1:3000/discovery/activate
```
