# Setup and configure

## Automated install (recommended)

From repo root:

```powershell
.\scripts\setup.ps1
```

This will:

1. Start **Postgres + MinIO** via Docker (no AWS account)
2. Create `apps/api_server/.env` from `.env.example`
3. Prompt for JWT secrets (install-time)
4. Run `dart pub get` / `flutter pub get`

Re-run secrets only:

```powershell
.\scripts\configure.ps1
```

Skip Docker (containers already running):

```powershell
.\scripts\setup.ps1 -SkipDocker
```

Run **API inside Docker** as well (full stack in containers):

```powershell
.\scripts\setup.ps1 -WithApiContainer
# API at http://127.0.0.1:8080
```

## Mobile install-time config

The Flutter app stores the API URL in **SecureStore** on first launch (`/install` screen):

| Preset | URL | When |
|--------|-----|------|
| Android emulator + host API | `http://10.0.2.2:8080` | Default dev |
| Physical device on LAN | `http://<PC-LAN-IP>:8080` | Same Wi‑Fi |
| Desktop / iOS sim | `http://127.0.0.1:8080` | API on same machine |

Release APKs should **not** rely on `--dart-define=API_BASE_URL` in production — users enter the URL at install. Build scripts may still pass a default for CI.

## API environment (`apps/api_server/.env`)

### Local / Docker (no AWS)

| Variable | Example |
|----------|---------|
| `STORAGE_BACKEND` | `local` |
| `DATABASE_URL` | `postgresql://carwash:carwash_dev@127.0.0.1:5433/carwash` |
| `S3_ENDPOINT` | `http://127.0.0.1:9000` |
| `S3_ACCESS_KEY` / `S3_SECRET_KEY` | `minioadmin` |
| `S3_BUCKET` | `carwash-images` |
| `JWT_SECRET` / `JWT_REFRESH_SECRET` | Random strings |

`S3_IMAGE_STORAGE_CLASS` is **ignored** when `STORAGE_BACKEND=local`.

### AWS production (install on VM / Secrets Manager)

| Variable | Notes |
|----------|-------|
| `STORAGE_BACKEND` | `aws` |
| `S3_ENDPOINT` | Regional endpoint or omit for AWS SDK default |
| `S3_IMAGE_STORAGE_CLASS` | `GLACIER_IR` (default when aws) |
| `S3_ANALYTICS_BUCKET` | Optional; defaults to `S3_BUCKET` |
| `ANALYTICS_EXPORT_SCHEDULER_SECRET` | For `POST /analytics/export` cron |

Apply Terraform buckets, then map outputs into the server `.env` at deploy — see [aws-deployment.md](aws-deployment.md).

## Production Docker (single VM)

```powershell
cd infra\docker
copy .env.prod.example .env
# edit secrets
docker compose -f docker-compose.prod.yml up -d --build
```

## Smoke test

```powershell
.\scripts\migration-smoke.ps1
```
