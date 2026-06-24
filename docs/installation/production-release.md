# Production release deployment

Use when promoting a tested build to **production**. Complete [setup-and-configure.md](setup-and-configure.md) on **staging** first.

---

## Roles

| Role | Responsibility |
|------|----------------|
| Release engineering | Tag, CI, backend deploy, APK, checksum |
| Platform / cloud | Terraform, SAM, Secrets Manager, EC2 API host |
| QA | [`../SmokeTestProcedure.md`](../SmokeTestProcedure.md) |
| Security | OWASP / secret-scan — [`../DELIVERABLES.md`](../DELIVERABLES.md) |

---

## Pre-release gate (Required)

```bash
git checkout main && git pull
npm ci
npm run build --workspace @carwash/design-tokens
npm run typecheck
npm run test
```

| Check | Required? |
|-------|-----------|
| CI green on same commit | **Required** |
| Staging UAT | **Required** |
| No `.env` / keystore in git | **Required** |
| Mobile: runtime discovery only (no tenant secrets in APK) | **Required** |
| Plate Recognizer + Hugging Face keys valid | **Required** |
| Live messaging (if used) | **Optional** |
| Git tag `vX.Y.Z` | **Optional** (recommended) |

---

## Deployment order

```mermaid
flowchart LR
  subgraph infra [Infrastructure]
    TF[Terraform Cognito + S3]
    EC2TF[EC2 Terraform ECR + t4g]
    SAM[SAM Discovery API]
    SEC[Secrets Manager]
  end
  subgraph runtime [Runtime]
    API[API Docker on EC2]
    TUN[Cloudflare Tunnel]
    DISC[Discovery tenant row]
  end
  subgraph clients [Clients]
    WEB[Web admin static]
    APK[Android APK]
  end
  TF --> SEC
  EC2TF --> API
  SEC --> API
  SAM --> DISC
  API --> TUN
  TUN --> DISC
  API --> WEB
  DISC --> APK
```

Skip Terraform/SAM/EC2 when stacks unchanged.

---

## R1 — Infrastructure

**Optional** when stacks unchanged. **Required** when Cognito/S3/Discovery/EC2 definitions change.

| Stack | Path | When |
|-------|------|------|
| Cognito + S3 | `infra/terraform` | Pool or bucket changes |
| EC2 + ECR | `infra/ec2/terraform` | First API host or instance/role changes |
| Discovery | `infra/discovery` | Mobile tenant resolve |

See [aws-deployment.md](aws-deployment.md) and [serverless-api-deployment.md](serverless-api-deployment.md).

---

## R2 — Production secrets

**Required** — Secrets Manager JSON secret → `/opt/carwash/.env` on the API host (see [ec2-api-deployment.md § Production secrets](ec2-api-deployment.md#2-production-secrets)).

| Secret | Required? |
|--------|-----------|
| `JWT_SECRET`, `JWT_REFRESH_SECRET` | **Required** |
| `JWT_SECRET`, `JWT_REFRESH_SECRET`, S3 bucket | **Required** |
| `analyzePlateEnabled` / `analyzeBodyEnabled` in tenant DynamoDB row | **Required** (default `false`) |
| `AWS_REGION`, `AWS_S3_BUCKET` | **Required** |
| `COGNITO_*` | **Optional** (if using Cognito) |
| Messaging (`WHATSAPP_*`, `TWILIO_*`, `MESSAGING_*`) | **Optional** |
| `DATABASE_URL` | **Optional** (RDS) |
| `PROVISION_WEBHOOK_SECRET`, webhooks, onboarding tokens | **Optional** |
| `EXPO_TOKEN`, Android keystore | **Optional** (EAS only) |
| `RETENTION_SCHEDULER_SECRET` | **Optional** (scheduled retention reconcile) |

`NODE_ENV=production`. **No static AWS keys** on the server — EC2 IAM role for S3.

---

## R3 — Build backend

**Required** (also built inside the Docker image for R4):

```bash
npm ci
npm run build --workspace @carwash/shared
npm run build --workspace @carwash/api
```

Container entrypoint: `node packages/api/dist/server.js`

---

## R4 — Deploy API

**Required** for production — **EC2 t4g.micro + Docker + ECR** (no ALB). Full procedure: **[ec2-api-deployment.md](ec2-api-deployment.md)**.

Summary:

```bash
export AWS_REGION=<region>
export EC2_HOST=<instance-host>
./infra/ec2/scripts/deploy.sh
```

| Check | Expected |
|-------|----------|
| On-instance health | `GET http://127.0.0.1:3000/api/v1/health` → `200` |
| Public health | `GET https://api.<domain>/api/v1/health` → `200` (after Cloudflare Tunnel) |

Optional: `ENABLE_CLOUDFLARE_TUNNEL=1` on deploy when `cloudflared.env` is configured.

---

## R5 — Discovery tenant registry

**Required** for production mobile.

Update `infra/discovery/scripts/sample-tenant.json` (`apiBaseUrl`: `https://api.<domain>`) and seed DynamoDB — see [aws-deployment.md](aws-deployment.md).

---

## R6 — Web admin

**Optional**

```bash
VITE_API_BASE=https://api.<domain>/api/v1 npm run build -w @carwash/web
```

---

## R7 — Android APK

**Required** for field operators (typical release).

`eas build --profile production` — [mobile-android.md](mobile-android.md).

---

## R8 — Post-deploy verification

**Required:** [`../SmokeTestProcedure.md`](../SmokeTestProcedure.md)

---

## R9 — Sign-off

**Required:** [`../DELIVERABLES.md`](../DELIVERABLES.md)

---

## Rollback

| Component | Action |
|-----------|--------|
| API | Redeploy previous ECR tag: `IMAGE_TAG=<prev> ./infra/ec2/scripts/deploy.sh` |
| Discovery | Restore DynamoDB tenant row |
| Mobile | Previous APK |
| Terraform / SAM / EC2 | Change review only |

---

## Staging vs production

| Item | Staging | Production |
|------|---------|------------|
| Messaging | **Optional** mock / sandbox | Live if enabled |
| EAS profile | `preview` | `production` |
| Discovery | Staging URL | Prod custom domain |
| API host | Smaller EC2 or same stack | t4g.micro + Cloudflare |
