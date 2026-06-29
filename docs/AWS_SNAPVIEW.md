# Deploying Car Wash Platform on AWS (SnapView account)

Current stack: **Flutter mobile** (`apps/flutter_app`), **Discovery SAM** (`infra/discovery`), **per-client serverless SAM** (`infra/serverless/`). Legacy: **Dart API** (`apps/api_server`) on Docker VM.

## Target architecture (serverless)

1. **Discovery** — SAM Lambda + DynamoDB in **platform** account ([`installation/production-sam-deployment.md`](installation/production-sam-deployment.md) Part 1).
2. **Client API** — **One SAM stack per client** in the client AWS account ([`serverless/README.md`](serverless/README.md)).
3. **DynamoDB** — Operational data, 30-min query cache, daily Athena sync quotas.
4. **S3** — Media (presigned uploads, Phase 3+) and analytics JSONL.gz exports.
5. **Glue + Athena** — Analytics from day one (partition projection in SAM template).

Legacy VM path: Docker Compose per tenant ([`installation/production-sam-deployment.md`](installation/production-sam-deployment.md) Part 2) until migration Phase 5.

## Environment variables

### Serverless client stack (`infra/serverless/`)

Configured via SAM parameters and Lambda env (Phase 1+). Key values:

| Setting | Source |
|---------|--------|
| JWT secret | SSM `/carwash/discovery/jwt-secret` (same as Discovery) |
| Ops / cache / quota tables | CloudFormation outputs |
| Media / analytics buckets | CloudFormation outputs |
| Athena workgroup | CloudFormation outputs |
| Cache TTL | 1800 s (30 min) |
| Sync limits | Supervisor 20/day, Owner 30/day |

### Legacy Dart API (`apps/api_server`)

| Variable | When | Notes |
|----------|------|-------|
| `AWS_REGION` | `STORAGE_BACKEND=aws` | e.g. `eu-north-1` |
| `S3_BUCKET` | `STORAGE_BACKEND=aws` | Private bucket for wash images |
| `S3_ANALYTICS_PREFIX` | Optional | Prefix for JSONL analytics exports |
| `JWT_SECRET` | Production | Must match Discovery SSM `/carwash/discovery/jwt-secret` for QR enrollment |

Local dev uses MinIO from `infra/docker/docker-compose.dev.yml` (`STORAGE_BACKEND=local`).

### Bucket layout (analytics exports)

```
s3://carwash-analytics-{slug}-{account}-{stage}/
  analytics/scope_id={enterpriseId}/jobs/dt=YYYY-MM-DD/part-*.jsonl.gz
```

Media keys (Phase 3+): `{enterpriseId}/jobs/{jobId}/{imageId}`.

## Frontend / mobile

- **Mobile (Flutter)** — Production APK with `DISCOVERY_BASE_URL` only; tenant `apiBaseUrl` resolved at install time (points to client `TenantApiUrl`).
- **Web** — Future / separate; API base URL from deployment config.

See [`serverless/README.md`](serverless/README.md) for migration phases and [`CARWASH_SNAPVIEW_IMPLEMENTATION_PLAN.md`](CARWASH_SNAPVIEW_IMPLEMENTATION_PLAN.md) for long-term SnapView alignment.
