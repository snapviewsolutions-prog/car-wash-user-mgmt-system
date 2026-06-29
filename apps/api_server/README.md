# Car Wash API Server

Dart [Shelf](https://pub.dev/packages/shelf) API for the car wash platform.

## Prerequisites

- Dart SDK 3.10+
- PostgreSQL and MinIO (see `infra/docker/docker-compose.dev.yml`)

Copy `.env.example` values into `.env` before running.

## Object storage

| Mode | Config | Notes |
|------|--------|-------|
| **Local dev** | `STORAGE_BACKEND=local` + MinIO in Docker | No AWS account; Glacier class ignored |
| **AWS prod** | `STORAGE_BACKEND=aws` + `S3_IMAGE_STORAGE_CLASS=GLACIER_IR` | Low-cost image tier |

## Analytics export

Nightly jobs/revenue export to `analytics/scope_id=…/jobs|revenue/dt=YYYY-MM-DD/*.jsonl.gz` (Athena-compatible NDJSON gzip):

```powershell
dart run bin/analytics_export.dart
dart run bin/analytics_export.dart --date 2026-06-25
```

HTTP trigger (when `ANALYTICS_EXPORT_SCHEDULER_SECRET` is set):

```http
POST /analytics/export?date=2026-06-25
X-Analytics-Export-Secret: <secret>
```

## Run the server

```powershell
cd d:\Github\carwashapp\apps\api_server
dart run bin/server.dart
```

Health check: `GET http://localhost:8080/health`

## Retention purge (Phase 7)

Per vehicle, only images from the **latest job** are kept. Within that job, images older than **7 days** are removed, and the rolling window is capped at **50 MB** (oldest images deleted first). Images from older jobs are always purged.

### Manual run (Windows dev)

Run these in **PowerShell** — not the cron line below.

```powershell
cd d:\Github\carwashapp\apps\api_server
dart run bin/seed_retention_test_data.dart   # optional: seed test vehicle + images
dart run bin/retention_purge.dart --dry-run
dart run bin/retention_purge.dart
```

`--dry-run` prints purge candidates without deleting anything. A live run logs how many images were deleted and bytes freed.

### Tests

```powershell
dart test test/retention_purge_test.dart
```

### Production schedule (Linux VM only)

On the production VM, add this to crontab (`crontab -e`). **Do not run this line in PowerShell** — it is Linux cron syntax, not a Windows command.

```cron
0 3 * * 0 cd /opt/carwash/apps/api_server && dart run bin/retention_purge.dart >> /var/log/carwash-retention.log 2>&1
```

Runs weekly on Sundays at 03:00. Adjust the path if the deployed app lives elsewhere.

## Docker

```powershell
docker build . -t carwash-api
docker run -it -p 8080:8080 --env-file .env carwash-api
```
