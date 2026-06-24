# EC2 API runtime (t4g.micro + Docker, no ALB)

Low-cost production host for `@carwash/api`: **Amazon Linux 2023 (arm64)** + **Docker** + optional **Cloudflare Tunnel**. No Application Load Balancer.

| Component | Path |
|-----------|------|
| Terraform (EC2, ECR, IAM) | [`terraform/`](terraform/) |
| Production Compose | [`docker-compose.prod.yml`](docker-compose.prod.yml) |
| Deploy scripts | [`scripts/`](scripts/) |
| Install guide | [`../../docs/installation/ec2-api-deployment.md`](../../docs/installation/ec2-api-deployment.md) |

## Quick start

1. Apply shared infra: `infra/terraform` (Cognito + S3) and `infra/discovery` (SAM).
2. Copy `infra/ec2/terraform/terraform.tfvars.example` → `terraform.tfvars`, set `s3_bucket_name` and `aws_region`.
3. `cd infra/ec2/terraform && terraform init && terraform apply`
4. Create Secrets Manager secret `carwash/prod/api` (JSON keys matching `env/api.env.production.example`).
5. On instance (SSM or SSH): steps 1-7 in [EC2 install guide](../../docs/installation/ec2-api-deployment.md#ec2-instance-setup-load-env-from-secrets-manager-steps-1-7) (`load-env-from-secrets.sh`, `docker-compose.prod.yml`).
6. Workstation: `export AWS_REGION=... EC2_HOST=...` → `./infra/ec2/scripts/deploy.sh`

## Scripts

| Script | Where |
|--------|--------|
| `build-push.sh` | Workstation — build arm64 image, push ECR |
| `deploy.sh` | Workstation — build-push + SSH deploy |
| `deploy-on-host.sh` | EC2 — pull image, `docker compose up` |
| `load-env-from-secrets.sh` | EC2 — write `/opt/carwash/.env` from Secrets Manager |

## SSM (no SSH)

Requires the [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html) on your workstation (or use EC2 Console → Connect → Session Manager).

**Windows (if `aws ssm` says plugin not found but full path works):**

```powershell
$env:AWS_REGION = "eu-north-1"
.\infra\ec2\scripts\ssm-connect.ps1
```

**Linux / macOS:**

```bash
aws ssm start-session --target "$(terraform output -raw ec2_instance_id)" --region "$AWS_REGION"
```

Full connect + `.env` load procedure: [ec2-api-deployment.md §2](../../docs/installation/ec2-api-deployment.md#ec2-instance-setup-load-env-from-secrets-manager-steps-1-7).
