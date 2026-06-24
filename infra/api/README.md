# Serverless API (Lambda + HTTP API)

Production path for `@carwash/api` — **no EC2, no Cloudflare Tunnel**. Pay per request; recurring cost is mainly **S3** storage.

| Item | Path |
|------|------|
| SAM template | [`template.yaml`](template.yaml) |
| Handler | [`../../packages/api/src/lambda.ts`](../../packages/api/src/lambda.ts) |
| Install guide | [`../../docs/installation/serverless-api-deployment.md`](../../docs/installation/serverless-api-deployment.md) |

## Deploy (summary)

1. Deploy shared infra: `infra/terraform` (Cognito + S3) and `infra/discovery` (tenant registry).
2. Seed tenant row in DynamoDB with `apiBaseUrl` pointing to this stack’s output (after first deploy, update row and redeploy discovery clients only).
3. From repo root:

```bash
npm ci
npm run build -w @carwash/shared
cd infra/api
sam build
sam deploy --guided
```

Pass parameters: `TenantRegistryTableName`, `S3BucketName`, JWT secrets, Cognito IDs.

## Local

`npm run api:dev` still uses Express on port 3000. Lambda entry is not used locally.
