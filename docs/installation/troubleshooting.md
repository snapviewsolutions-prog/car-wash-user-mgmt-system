# Troubleshooting

| Symptom | Fix |
|---------|-----|
| App “Cannot reach API” on install | Start API: `dart run bin/server.dart` in `apps/api_server`, or `docker compose --profile api up` |
| Android emulator cannot hit API | Use `http://10.0.2.2:8080`, not `127.0.0.1` |
| `DATABASE_URL is not set` | Copy `apps/api_server/.env.example` → `.env` or run `.\scripts\setup.ps1` |
| Postgres connection refused | `docker compose -f infra/docker/docker-compose.dev.yml up -d` |
| Blob storage failed | Ensure MinIO is up on port 9000; check `S3_*` in `.env` |
| `JWT_SECRET` errors | Re-run `.\scripts\configure.ps1` |
| Analytics export 503 | Set `ANALYTICS_EXPORT_SCHEDULER_SECRET` in `.env` for HTTP export |

Smoke test: `.\scripts\migration-smoke.ps1`
