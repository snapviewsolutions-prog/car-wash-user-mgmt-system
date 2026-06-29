# Serverless deployment checklist

End-to-end steps for a new client on the serverless stack.

## 1. Platform — Discovery (once)

```powershell
cd infra\discovery\lambda; npm install; cd ..; sam build; sam deploy --guided
aws ssm put-parameter --name "/carwash/discovery/jwt-secret" --type SecureString --value "<secret>"
```

## 2. Client — deploy stack

```powershell
.\infra\serverless\scripts\deploy-client-stack.ps1 `
  -EnterpriseSlug khalidco `
  -EnterpriseId KhalidCoCarwash `
  -Profile client-prod `
  -BudgetAlertEmail ops@example.com
```

Capture `TenantApiUrl` from stack outputs.

## 3. Seed enterprise data

```powershell
.\infra\serverless\scripts\seed-enterprise.ps1 `
  -TableName carwash-ops-khalidco-prod `
  -EnterpriseId KhalidCoCarwash
```

## 4. Wire Discovery tenant row

Edit `infra/discovery/sample-tenant.json` — set `apiBaseUrl` to `TenantApiUrl`.

```powershell
# Platform account
.\infra\discovery\scripts\seed-tenant.ps1 -TableName carwash-tenant-registry-prod
```

## 5. Verify API

```powershell
$api = "https://....amazonaws.com/prod"
curl.exe -sS "$api/health"
curl.exe -sS -X POST "$api/auth/login" -H "Content-Type: application/json" `
  -d '{"enterpriseId":"KhalidCoCarwash","email":"owner@example.com","password":"ChangeMe123!"}'
```

## 6. Production APK

```powershell
.\scripts\flutter-build-release-apk.ps1 `
  -ProductionInstall `
  -DiscoveryBaseUrl "https://discovery.example.com/prod"
```

## 7. Analytics

**Summary sheets** use live DynamoDB rollups and work as soon as jobs are completed — no Athena export required.

**Operations / Finance** charts need Athena data. EventBridge runs the S3 export at **23:00 IST (17:30 UTC)**. Trigger manually before the first scheduled run:

```powershell
aws lambda invoke --function-name carwash-analytics-export-khalidco-prod out.json
```

Then `POST /analytics/query` from owner/supervisor app (subject to sync quotas).

## Checklist

- [ ] JWT secret matches Discovery SSM and client stack SSM path
- [ ] Stack deployed, health OK
- [ ] Enterprise seeded with owner user
- [ ] Discovery `apiBaseUrl` updated
- [ ] Mobile login works
- [ ] Image presigned upload works
- [ ] Budget alert email confirmed
- [ ] First analytics export landed in S3

See [README.md](README.md) for architecture details.
