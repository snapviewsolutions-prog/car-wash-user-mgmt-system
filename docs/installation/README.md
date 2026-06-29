# Installation (Dart stack)

The platform is **Flutter + Dart API** only. Configuration happens at **install time**, not in the APK or Docker image build.

| App | Path |
|-----|------|
| API server | `apps/api_server` |
| Mobile | `apps/flutter_app` |
| Local backing services | `infra/docker/docker-compose.dev.yml` |
| Optional AWS (S3 buckets) | `infra/terraform` |
| **Production client API (serverless)** | `infra/serverless` |
| Platform discovery | `infra/discovery` |

## Quick start (no AWS)

```powershell
.\scripts\setup.ps1
cd apps\api_server
dart run bin/server.dart
```

In another terminal:

```powershell
cd apps\flutter_app
flutter run
```

On first launch the app shows **Server Setup** — pick a local Docker preset (`10.0.2.2:8080` for Android emulator) or enter your API URL. Nothing tenant-specific is compiled into the APK.

## Guides

| Doc | Purpose |
|-----|---------|
| [setup-and-configure.md](setup-and-configure.md) | Install wizard, Docker modes, production `.env` |
| [requirements.md](requirements.md) | Tooling and env vars |
| [production-sam-deployment.md](production-sam-deployment.md) | **Production:** Discovery SAM + client API workload |
| [../serverless/README.md](../serverless/README.md) | **Serverless migration** (per-client SAM, Phase 0+) |
| [../serverless/DEPLOYMENT.md](../serverless/DEPLOYMENT.md) | **Serverless:** full deploy checklist |
| [apk-generation.md](apk-generation.md) | **APK builds:** developer platform and production platform (standalone sections) |
| [mobile-android.md](mobile-android.md) | Flutter Android dev + install |
| [troubleshooting.md](troubleshooting.md) | Common failures |
| [aws-deployment.md](aws-deployment.md) | Optional Terraform (S3, Cognito) |

## Health checks

| Service | URL |
|---------|-----|
| API | `GET http://127.0.0.1:8080/health` |
| MinIO console | `http://127.0.0.1:9001` |
| Postgres | `localhost:5433` |

## Nightly jobs (on API host)

```powershell
dart run bin/retention_purge.dart
dart run bin/analytics_export.dart
```

Or `POST /analytics/export` with header `X-Analytics-Export-Secret` when configured.
