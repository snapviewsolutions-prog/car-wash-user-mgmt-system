# Zero build-time secrets + Serverless Discovery (Option 2)

## Architecture

| Layer | Responsibility |
|-------|----------------|
| **API Gateway** | `POST https://discovery.carwashplatform.com/resolve` (custom domain) |
| **Lambda `resolveTenant`** | Validates `tenantCode`, reads DynamoDB `TenantRegistry` |
| **Mobile** | Tenant code only at setup; stores `apiBaseUrl` + Cognito fields in **hardware-backed SecureStore** |

No `EXPO_PUBLIC_*` tenant URLs or Cognito IDs in EAS/production builds.

## Deploy (`infra/discovery`)

Install/build/deploy (including **esbuild** as a Lambda `dependency` for SAM, stack parameters, and guided-deploy prompts): **[`infra/discovery/README.md`](../infra/discovery/README.md)**.

```bash
cd infra/discovery
npm install --prefix lambda/resolveTenant
sam build
sam deploy --guided
```

Seed DynamoDB (replace table name with stack output `TenantRegistryTableName`):

```bash
./scripts/seed-tenant.sh TenantRegistry-prod scripts/sample-tenant.json
```

Map custom domain `discovery.carwashplatform.com` to the HTTP API stage (Route53 + ACM).

## Mobile flow

1. Cold start → `isSetupComplete()` (non-sensitive flag)
2. Missing → **Setup**: user enters tenant code → `POST /resolve`
3. Persist config with `requireAuthentication: true` on SecureStore keys
4. **App lock** → biometric / PIN → `releaseInstallationConfig()` + `releaseSessionTokens()`
5. Main app uses decrypted `apiBaseUrl` only in memory

### Emulator + SAM local

1. `sam local start-api` in `infra/discovery`
2. In Setup (dev build only), optional override URL: `http://10.0.2.2:3000/resolve`
3. Seed `DEMO` row pointing `apiBaseUrl` to `http://10.0.2.2:3000`

## Monolith fallback

`GET /api/v1/discovery/tenants/:code` on `@carwash/api` remains for local dev without SAM; **production mobile uses serverless `/resolve` only**.
