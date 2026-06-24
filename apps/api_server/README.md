# Car Wash API Server

Dart [Shelf](https://pub.dev/packages/shelf) API for the car wash platform.

## Prerequisites

- Dart SDK 3.10+
- PostgreSQL and MinIO (see `infra/docker/docker-compose.dev.yml`)

Copy `.env.example` values into `.env` before running.

## Run the server

```powershell
cd d:\Github\carwashapp\apps\api_server
dart run bin/server.dart
```

Health check: `GET http://localhost:8080/health`

## Retention purge (Phase 7)

Job images are capped at **50 MB per vehicle** over a rolling **7-day** window. When a vehicle exceeds that limit, the oldest images in the window are removed (database row and blob).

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
