# Serverless migration

Replaces the Dart monolith + VM with **one SAM stack per client** in [`../../infra/serverless/`](../../infra/serverless/).

## Architecture decisions (locked)

| Topic | Choice |
|-------|--------|
| Stack topology | **One stack per client** (client AWS account) |
| Auth | **Custom JWT** (bcrypt + HS256, SSM secret shared with Discovery) |
| Operational DB | **DynamoDB** on-demand (no Postgres/EC2) |
| Analytics | **Athena from day one** (Glue + nightly S3 JSONL.gz export) |
| Sync quotas | Supervisor **20/day**, Owner **30/day** (enterprise-wide, UTC) |
| Caching | **30 min** TTL on device + DynamoDB cache; cache hits **do not** consume quota |
| Images | Presigned S3 + async SQS purge; legacy base64 supported |

## Phases (complete)

| Phase | Status | Deliverable |
|-------|--------|-------------|
| 0 | ✅ | SAM infrastructure shell |
| 1 | ✅ | Auth, enterprise bootstrap, health |
| 2 | ✅ | Centers, users, vehicles, jobs, patrons CRUD |
| 3 | ✅ | Presigned S3 images + SQS retention purge |
| 4 | ✅ | Athena query, sync quotas, nightly export, device cache |
| 5 | ✅ | Flutter adapters, seed script, docs |

## Documents

| Doc | Purpose |
|-----|---------|
| [DYNAMODB_ACCESS_PATTERNS.md](DYNAMODB_ACCESS_PATTERNS.md) | Single-table keys and GSIs |
| [DEPLOYMENT.md](DEPLOYMENT.md) | End-to-end deploy checklist |
| [`../../infra/serverless/README.md`](../../infra/serverless/README.md) | Operator guide |

## Legacy (retained for local dev)

| Path | Status |
|------|--------|
| `infra/discovery/` | **Keep** — platform tenant registry |
| `apps/api_server/` | **Legacy** — local dev reference |
| `infra/docker/docker-compose.prod.yml` | **Deprecated** for new clients |

## Cost

Target **≤ $2/month per client account** with caching, sync quotas, and budget alarms.
