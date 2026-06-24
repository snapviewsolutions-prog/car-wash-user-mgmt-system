# EC2 API deployment (t4g.micro + Docker)

> **Deprecated for new deployments.** Use [serverless-api-deployment.md](serverless-api-deployment.md) (Lambda + HTTP API, no EC2, no Cloudflare).

**Legacy production R4 path** for `@carwash/api`: one **t4g.micro** instance, **Docker**, **no ALB**. HTTPS via **Cloudflare Tunnel** (or another reverse proxy you manage).

Prerequisites: [aws-deployment.md](aws-deployment.md) (Terraform Cognito + S3, SAM Discovery) and [production-release.md](production-release.md) gates (R1–R3).

---

## Architecture

```text
Mobile / Web
     │
     ├──► discovery.<domain>  (SAM — POST /resolve)
     │
     └──► api.<domain>        (Cloudflare Tunnel → EC2 localhost:3000)
                │
                └── Docker: carwash-api (Express + in-process AI)
                         IAM instance role → S3 wash media
```

| Item | Choice |
|------|--------|
| Compute | `t4g.micro` (ARM), Amazon Linux 2023 |
| Image registry | ECR (`infra/ec2/terraform`) |
| Secrets | Secrets Manager → `/opt/carwash/.env` |
| Public ingress | **Cloudflare Tunnel** (no ALB, no open port 443 on EC2) |
| API bind | `127.0.0.1:3000` only |

Estimated AWS (5 outlets, ~7k images/mo, 7-day retention): **~$6–10/mo** after free tier (instance + Secrets Manager; S3 within free tier).

---

## 1. Provision EC2 + ECR

```bash
cd infra/ec2/terraform
cp terraform.tfvars.example terraform.tfvars
# Edit: aws_region, name_prefix, s3_bucket_name (from infra/terraform output)
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

| Output | Use |
|--------|-----|
| `ecr_repository_url` | Docker push target |
| `ec2_instance_id` | SSM session |
| `ssm_start_session_command` | Shell on host |

**Optional:** `ssh_key_name` + `admin_ssh_cidr` in `terraform.tfvars` for SSH. Otherwise use **SSM Session Manager** only (IAM policy included).

---

## 2. Production secrets

Create a Secrets Manager secret (JSON), e.g. `carwash/prod/api`:

```json
{
  "NODE_ENV": "production",
  "PORT": "3000",
  "JWT_SECRET": "...",
  "JWT_REFRESH_SECRET": "...",
  "PLATERECOGNIZER_TOKEN": "...",
  "HUGGINGFACE_API_KEY": "...",
  "AWS_REGION": "eu-north-1",
  "AWS_S3_BUCKET": "your-bucket",
  "COGNITO_USER_POOL_ID": "...",
  "COGNITO_REGION": "eu-north-1",
  "COGNITO_APP_CLIENT_IDS": "...",
  "RETENTION_SCHEDULER_SECRET": "..."
}
```

Do **not** put `AWS_ACCESS_KEY_ID` on the instance — the EC2 IAM role grants S3 access.

Template: [`infra/ec2/env/api.env.production.example`](../../infra/ec2/env/api.env.production.example).

### EC2 instance setup: load env from Secrets Manager (steps 1-7)

These steps run **on the EC2 host** (or via SSM from your workstation). They fetch the JSON secret and write `/opt/carwash/.env`, which Docker uses when you deploy the API.

**Before you start**

| Requirement | Notes |
|-------------|--------|
| EC2 provisioned | Section 1 (`terraform apply`) completed |
| Secret in Secrets Manager | JSON secret, e.g. `carwash/prod/api` (see above) |
| `load-env-from-secrets.sh` on host | Copy from [`infra/ec2/scripts/load-env-from-secrets.sh`](../../infra/ec2/scripts/load-env-from-secrets.sh) to `/opt/carwash/` (step 2) |
| EC2 can read the secret | Instance IAM role needs `secretsmanager:GetSecretValue` on that secret. If the script fails with `AccessDenied`, add the policy to the EC2 role in `infra/ec2/terraform/iam.tf` and re-apply |

#### Step 1 — Connect to the instance

**Option A — SSM Session Manager (default; no SSH key)**

On your workstation you need the [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html) in addition to AWS CLI v2.

**Windows — install plugin**

1. Download: https://s3.amazonaws.com/session-manager-downloads/plugin/latest/windows/SessionManagerPluginSetup.exe  
2. Run the installer as Administrator (default path: `C:\Program Files\Amazon\SessionManagerPlugin\bin\`).  
3. Verify in a new PowerShell window:

   ```powershell
   session-manager-plugin --version
   ```

   If you get **“term 'session-manager-plugin' is not recognized”** but the installer finished, the plugin is often installed but not on `PATH`. Check and fix:

   ```powershell
   # Installed here by default?
   Test-Path "C:\Program Files\Amazon\SessionManagerPlugin\bin\session-manager-plugin.exe"

   # Works with full path?
   & "C:\Program Files\Amazon\SessionManagerPlugin\bin\session-manager-plugin.exe" --version

   # Add to user PATH permanently, then open a NEW PowerShell window
   $pluginBin = "C:\Program Files\Amazon\SessionManagerPlugin\bin"
   $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
   if ($userPath -notlike "*$pluginBin*") {
     [Environment]::SetEnvironmentVariable("Path", "$userPath;$pluginBin", "User")
   }
   session-manager-plugin --version
   ```

**Connect (PowerShell) — recommended on Windows**

If `session-manager-plugin --version` works with a **full path** but `aws ssm start-session` still says **SessionManagerPlugin is not found**, your terminal (often **Cursor’s integrated terminal**) was started **before** `PATH` was updated. Fix options:

1. **Use the connect script** (prepends plugin to `PATH` for that run):

   ```powershell
   cd D:\Github\carwashapp
   $env:AWS_REGION = "eu-north-1"
   .\infra\ec2\scripts\ssm-connect.ps1
   ```

2. **Or prepend `PATH` manually** in the same window, then start the session:

   ```powershell
   $env:Path = "C:\Program Files\Amazon\SessionManagerPlugin\bin;" + $env:Path
   session-manager-plugin --version
   cd infra\ec2\terraform
   $env:AWS_REGION = "eu-north-1"
   aws ssm start-session --target (terraform output -raw ec2_instance_id) --region $env:AWS_REGION
   ```

3. **Or fully quit and restart Cursor** (not only the terminal tab), open a **new** PowerShell, verify `session-manager-plugin --version`, then run `aws ssm start-session`.

Use **Windows PowerShell** or **cmd**, not Git Bash/WSL, unless you also add the plugin to that environment’s `PATH`.

**Connect (manual)**

```powershell
cd infra\ec2\terraform
$env:AWS_REGION = "eu-north-1"
$instanceId = terraform output -raw ec2_instance_id
aws ssm start-session --target $instanceId --region $env:AWS_REGION
```

**Linux / macOS**

```bash
cd infra/ec2/terraform
export AWS_REGION=eu-north-1
aws ssm start-session --target "$(terraform output -raw ec2_instance_id)" --region "$AWS_REGION"
```

**Option B — AWS Console (no local plugin)**

EC2 → **Instances** → select the API instance → **Connect** → **Session Manager** → **Connect**. Use the same shell commands in steps 3–7 below.

**Option C — SSH (only if configured)**

If `ssh_key_name` and `admin_ssh_cidr` are set in `terraform.tfvars`:

```bash
ssh -i /path/to/key.pem ec2-user@<instance-public-ip>
```

Use `ec2-user` on Amazon Linux 2023.

**SSM troubleshooting**

| Symptom | Action |
|---------|--------|
| `SessionManagerPlugin is not found` but full-path `session-manager-plugin.exe --version` works | IDE terminal has stale `PATH` — run [`ssm-connect.ps1`](../../infra/ec2/scripts/ssm-connect.ps1) or prepend `PATH` (see above); or restart Cursor |
| `SessionManagerPlugin is not found` (plugin not installed) | Install the plugin (Windows steps above) or use Console **Connect** (option B) |
| `TargetNotConnected` | Wait a few minutes after instance launch; confirm the instance is **Online** in Systems Manager → **Fleet Manager** |
| `AccessDenied` on `start-session` | Your IAM user/role needs `ssm:StartSession` on the instance |

#### Step 2 — Install the loader script (first time only)

If `/opt/carwash/load-env-from-secrets.sh` does not exist yet:

**From your workstation (SCP, when SSH is enabled)**

```bash
scp -i /path/to/key.pem infra/ec2/scripts/load-env-from-secrets.sh ec2-user@<instance-ip>:/tmp/
```

**On the instance**

```bash
sudo mv /tmp/load-env-from-secrets.sh /opt/carwash/
sudo chmod +x /opt/carwash/load-env-from-secrets.sh
```

`/opt/carwash` is created at first boot by EC2 user-data; Docker and compose files also live there.

#### Step 3 — Install `jq` (JSON parser)

The loader converts secret JSON into `KEY=value` lines and requires `jq`.

```bash
sudo dnf install -y jq
```

First-boot user-data usually installs `jq` already. Skip install if:

```bash
jq --version
```

prints a version.

#### Step 4 — Set environment variables

In the **same shell session** where you will run the loader:

```bash
export AWS_REGION=eu-north-1
export CARWASH_SECRET_ID=carwash/prod/api
```

| Variable | Meaning |
|----------|---------|
| `AWS_REGION` | Region where the secret lives (must match Terraform and the secret) |
| `CARWASH_SECRET_ID` | Secrets Manager secret name or ARN |

Optional output path (default is fine):

```bash
export CARWASH_ENV_FILE=/opt/carwash/.env
```

#### Step 5 — Run the loader

```bash
sudo -E /opt/carwash/load-env-from-secrets.sh
```

- **`sudo`** — writes `/opt/carwash/.env` with mode `600`.  
- **`-E`** — preserves `AWS_REGION` and `CARWASH_SECRET_ID` for the root command. Without `-E`, `sudo` drops exports and the script exits with `set CARWASH_SECRET_ID` / `set AWS_REGION`.

The script calls `aws secretsmanager get-secret-value` using the **EC2 instance role** (not access keys in `.env`), then writes `/opt/carwash/.env`.

Success looks like:

```text
Wrote /opt/carwash/.env (12 keys)
```

#### Step 6 — Verify on the instance

```bash
sudo ls -la /opt/carwash/.env
sudo wc -l /opt/carwash/.env
```

Do not `cat` the file in shared logs (it contains secrets). To count keys without printing values:

```bash
sudo grep -c '^[A-Z]' /opt/carwash/.env
```

#### Step 7 — Next steps

1. Ensure [`infra/ec2/docker-compose.prod.yml`](../../infra/ec2/docker-compose.prod.yml) is on the host at `/opt/carwash/` (deploy script or manual copy).  
2. Deploy the API image (section 3: `deploy.sh` or `deploy-on-host.sh` on the instance).  
3. After the container is running, health check on the instance:

   ```bash
   curl -sS http://127.0.0.1:3000/api/v1/health
   ```

Re-run step 5 whenever you rotate secrets in Secrets Manager (overwrites `.env`; restart the API container to pick up new values).

**Loader troubleshooting**

| Problem | Action |
|---------|--------|
| `jq is required` | Run step 3: `sudo dnf install -y jq` |
| `set CARWASH_SECRET_ID` / `set AWS_REGION` | Re-export variables, then use `sudo -E` (not plain `sudo`) |
| `ResourceNotFoundException` | Create the secret in AWS; name must match `CARWASH_SECRET_ID` |
| `AccessDenied` on `GetSecretValue` | Grant `secretsmanager:GetSecretValue` on the secret to the EC2 IAM role |
| `Unable to locate credentials` | Confirm the instance has the Terraform IAM instance profile attached |
| Wrong or empty keys | Secret must be **JSON** `{"KEY":"value",...}` |

**One-shot (on EC2, after script is in `/opt/carwash`)**

```bash
command -v jq >/dev/null || sudo dnf install -y jq
export AWS_REGION=eu-north-1
export CARWASH_SECRET_ID=carwash/prod/api
sudo -E /opt/carwash/load-env-from-secrets.sh
```

---

## 3. Build and deploy (R4)

From repository root on your workstation (Docker with buildx):

```bash
export AWS_REGION=eu-north-1
export AWS_PROFILE=your-profile
export EC2_HOST=<public-ip-or-dns>   # optional Elastic IP; not required for Cloudflare

chmod +x infra/ec2/scripts/*.sh
./infra/ec2/scripts/deploy.sh
```

If you see `chmod: cannot access 'infra/ec2/scripts/*.sh'`, you are usually in the wrong directory or on the EC2 host shell (`sh-5.2`) where the repo is not present.

- Run deploy commands on your workstation in the cloned repo:

  ```bash
  cd /path/to/carwashapp
  chmod +x ./infra/ec2/scripts/*.sh
  ./infra/ec2/scripts/deploy.sh
  ```

- If you are intentionally deploying from inside EC2, use host-local deploy flow instead:

  ```bash
  sudo chmod +x /opt/carwash/deploy-on-host.sh
  export CARWASH_API_IMAGE=<ecr-url>:latest
  sudo -E /opt/carwash/deploy-on-host.sh
  ```

What `deploy.sh` does:

1. `docker buildx build --platform linux/arm64` → push to ECR  
2. `scp` `docker-compose.prod.yml` to `/opt/carwash/`  
3. SSH: `deploy-on-host.sh` → ECR login, `docker compose up -d api`  
4. `curl http://127.0.0.1:3000/api/v1/health` on the instance  

**Without SSH:** run `build-push.sh`, SSM to the host, copy compose + run `deploy-on-host.sh` manually (see [`infra/ec2/README.md`](../../infra/ec2/README.md)).

### Suggested production tuning

In `/opt/carwash/.env`:

```bash
AI_QUEUE_CONCURRENCY=4
```

---

## 4. HTTPS — Cloudflare Tunnel (no ALB)

1. In [Cloudflare Zero Trust](https://one.dash.cloudflare.com/) → **Networks** → **Tunnels** → create a tunnel.  
2. Copy the **tunnel token**. On EC2:

   ```bash
   sudo tee /opt/carwash/cloudflared.env <<EOF
   TUNNEL_TOKEN=your-token
   EOF
   sudo chmod 600 /opt/carwash/cloudflared.env
   ```

3. In the tunnel **Public Hostname** UI, route `api.<domain>` → `http://localhost:3000`.  
4. Start tunnel container:

   ```bash
   export CARWASH_API_IMAGE=<ecr-url>:latest
   export ENABLE_CLOUDFLARE_TUNNEL=1
   sudo -E /opt/carwash/deploy-on-host.sh
   ```

   Or from workstation: `ENABLE_CLOUDFLARE_TUNNEL=1 ./infra/ec2/scripts/deploy.sh`

5. Verify: `curl -fsS https://api.<domain>/api/v1/health`

**Alternative:** Caddy/nginx on the instance with Let’s Encrypt requires opening ports 80/443 and usually an Elastic IP — not the default path in this repo.

---

## 5. Discovery + mobile (R5)

Set `apiBaseUrl` in `infra/discovery/scripts/sample-tenant.json` to `https://api.<domain>` (no `/api/v1` suffix). Seed DynamoDB per [aws-deployment.md](aws-deployment.md).

---

## 6. Retention scheduler

Point EventBridge / cron at:

```http
POST https://api.<domain>/api/v1/retention/reconcile
X-Retention-Scheduler-Secret: <RETENTION_SCHEDULER_SECRET>
```

See `infra/terraform/retention_scheduler.tf` for optional rule wiring.

---

## Rollback

| Step | Action |
|------|--------|
| Image | `export IMAGE_TAG=<previous>` → `./infra/ec2/scripts/deploy.sh` |
| Compose | Restore previous `docker-compose.prod.yml` on host |
| Terraform | `terraform apply` with previous state only if instance definition changed |

---

## Local smoke test (Docker only)

```bash
docker build -t carwash-api:local .
docker run --rm -p 3000:3000 --env-file packages/api/.env carwash-api:local
curl http://127.0.0.1:3000/api/v1/health
```

---

## Files reference

| File | Purpose |
|------|---------|
| [`Dockerfile`](../../Dockerfile) | API production image |
| [`infra/ec2/docker-compose.prod.yml`](../../infra/ec2/docker-compose.prod.yml) | API + optional cloudflared |
| [`infra/ec2/terraform/`](../../infra/ec2/terraform/) | EC2, ECR, IAM, security group |
