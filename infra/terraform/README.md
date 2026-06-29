# Terraform — Cognito + S3

Provisioning **managed AWS services** for the Dart car-wash stack. The API runs from `apps/api_server` (Docker VM or `infra/docker/docker-compose.prod.yml`), not from this folder.

**New client deployments:** prefer [`../serverless/`](../serverless/) — per-client SAM stack includes S3, Glue, and Athena. Use this Terraform module for Cognito-only or legacy VM deployments.

| Resource | File | Notes |
|----------|------|--------|
| Cognito user pool, RBAC groups, mobile + web clients | `cognito.tf` | Optional — wire when auth moves to Cognito |
| S3 media bucket (optional) | `s3.tf` | `-var s3_bucket_name=...` for wash images (MinIO locally) |
| S3 analytics bucket (optional) | `s3.tf` | `-var s3_analytics_bucket_name=...` for future Parquet exports |
| Retention schedule rule (optional) | `retention_scheduler.tf` | EventBridge skeleton; target runs `retention_purge.dart` on API host |

## Plan and apply

```powershell
cd infra/terraform
terraform init
terraform apply -var aws_region=ap-south-1 -var s3_bucket_name=your-media-bucket
```

## Wire outputs at **install time** (not APK / image build)

| Output | Dart API env (`apps/api_server/.env` or prod secrets file) |
|--------|-------------------------------------------------------------|
| `s3_media_bucket` | `S3_BUCKET` |
| `s3_analytics_bucket` | (future analytics export) |
| `cognito_user_pool_id` | Cognito client config when enabled |

Local dev uses MinIO from `infra/docker/docker-compose.dev.yml` — run `.\scripts\setup.ps1` first.

## Retention

Image retention is **`dart run bin/retention_purge.dart`** on the API host (see `apps/api_server/README.md`). Optional EventBridge rule in `retention_scheduler.tf` is a reminder to wire SSM/cron on the VM.
