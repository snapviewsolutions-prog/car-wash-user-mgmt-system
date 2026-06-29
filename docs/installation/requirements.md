# Requirements

## Tools

| Tool | Version | Purpose |
|------|---------|---------|
| **Dart SDK** | 3.10+ | API server |
| **Flutter SDK** | Stable | Mobile app |
| **Docker Desktop** | Latest | Postgres + MinIO locally |
| **PowerShell** | 5+ | `scripts/setup.ps1` |

Optional: **Terraform** + **AWS CLI** for production S3/Cognito only.

## API environment (`apps/api_server/.env`)

### Required

| Variable | Notes |
|----------|-------|
| `DATABASE_URL` | Postgres connection string |
| `JWT_SECRET` | Access token signing |
| `JWT_REFRESH_SECRET` | Refresh token signing |
| `S3_ENDPOINT` | MinIO locally; AWS endpoint in prod |
| `S3_ACCESS_KEY` / `S3_SECRET_KEY` | MinIO defaults or IAM keys |
| `S3_BUCKET` | Image + analytics prefix bucket |

### Local dev defaults

| Variable | Value |
|----------|-------|
| `STORAGE_BACKEND` | `local` |
| `S3_ENDPOINT` | `http://127.0.0.1:9000` |
| `DATABASE_URL` | `postgresql://carwash:carwash_dev@127.0.0.1:5433/carwash` |

### AWS production (optional)

| Variable | Notes |
|----------|-------|
| `STORAGE_BACKEND` | `aws` |
| `S3_IMAGE_STORAGE_CLASS` | `GLACIER_IR` for infrequent image reads |
| `S3_ANALYTICS_BUCKET` | Standard-tier analytics datasets |
| `ANALYTICS_EXPORT_SCHEDULER_SECRET` | Nightly export HTTP trigger |

## Mobile

No secrets in the APK. API URL is entered at **install time** and stored in SecureStore.

Optional compile-time fallback: `--dart-define=API_BASE_URL=...` (dev/CI only).

## Checklist

- [ ] `.\scripts\setup.ps1` completed
- [ ] `GET http://127.0.0.1:8080/health` → `{"status":"ok"}`
- [ ] Flutter app passes **Server Setup** health check
- [ ] MinIO console at `http://127.0.0.1:9001` (optional)
