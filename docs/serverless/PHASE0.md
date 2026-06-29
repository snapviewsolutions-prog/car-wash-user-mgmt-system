# Phase 0 — per-client stack shell

Phase 0 provisions **infrastructure only** in the client AWS account. Business logic Lambdas arrive in Phases 1–4.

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

## Checklist

- [ ] Client AWS account credentials active (`aws sts get-caller-identity`)
- [ ] `sam build` succeeds under `infra/serverless/`
- [ ] Stack `carwash-{slug}-prod` deploys without errors
- [ ] `GET {TenantApiUrl}/health` returns `{"status":"ok","runtime":"serverless","phase":0}`
- [ ] S3 buckets exist (media, analytics, athena-results)
- [ ] Glue database + `carwash_jobs` table visible in console
- [ ] Athena workgroup `carwash-{slug}-prod` exists with 100 MB scan cap
- [ ] DynamoDB tables: ops, cache, sync-quota
- [ ] SQS purge queue + DLQ exist
- [ ] Budget email subscription confirmed (check inbox for AWS Budgets confirm link)
- [ ] Discovery tenant row `apiBaseUrl` updated to `TenantApiUrl` output
- [ ] `POST /discovery/resolve` returns new `apiBaseUrl` (platform account)

## Stack outputs

| Output | Use |
|--------|-----|
| `TenantApiUrl` | Discovery `apiBaseUrl`; mobile tenant API base |
| `OpsTableName` | Phase 1+ Lambda env |
| `CacheTableName` | 30-min query cache (Phase 4 analytics) |
| `SyncQuotaTableName` | Daily Athena sync counters (Phase 4) |
| `MediaBucketName` | Presigned image uploads (Phase 3) |
| `AnalyticsBucketName` | Nightly export destination (Phase 4) |
| `GlueDatabaseName` / `GlueJobsTableName` | Athena queries |
| `AthenaWorkGroupName` | Query execution |
| `PurgeQueueUrl` | Async retention worker (Phase 3) |

## What is NOT in Phase 0

- Auth, CRUD, images, analytics Lambdas
- JWT validation / SSM secret read on Lambdas (Phase 1)
- Nightly export EventBridge rule (Phase 4)
- Flutter presigned upload or cache layer (Phases 2–4)

## Verify Glue partition projection

After the first analytics export (Phase 4), Athena can query without `MSCK REPAIR`:

```sql
SELECT count(*) FROM carwash_jobs
WHERE scope_id = 'KhalidCoCarwash'
  AND dt BETWEEN '2026-06-01' AND '2026-06-07';
```

Partition projection is preconfigured in SAM for `EnterpriseId` parameter.

## Next: Phase 1

See [README.md](README.md) — auth Lambda, enterprise bootstrap, health DynamoDB ping, shared TypeScript packages under `infra/serverless/packages/shared/`.
