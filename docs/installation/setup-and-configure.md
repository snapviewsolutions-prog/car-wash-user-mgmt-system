# Setup and configure

## Automated install

From repository root:

```bash
npm run setup
```

Windows:

```powershell
.\scripts\setup.ps1
```

**What `setup` does (Required steps):**

1. Verifies Node 20+ and npm 10+
2. Runs `npm install`
3. Builds `@carwash/shared` and `@carwash/design-tokens`
4. Creates `packages/api/.env` and `packages/mobile/.env` from examples if missing
5. Runs the **interactive configure wizard** (unless skipped)

**Optional:** skip wizard:

```bash
CARWASH_SKIP_CONFIGURE=1 npm run setup
```

---

## Interactive configure wizard

Re-run anytime:

```bash
npm run configure
```

Implemented in [`scripts/lib/env-wizard.mjs`](../../scripts/lib/env-wizard.mjs).

### Wizard prompts (y/n = checkbox style)

| Prompt | Required? | Writes |
|--------|-----------|--------|
| Configure messaging and secrets now? | Optional skip | — |
| Generate JWT secrets? | Optional (or paste manually) | `JWT_SECRET`, `JWT_REFRESH_SECRET` |
| Plate / HF keys | **Optional** (stubs by default) | `PLATERECOGNIZER_TOKEN`, `HUGGINGFACE_API_KEY` |
| Tenant analyze flags | **Required** (prod) | DynamoDB tenant row: `analyzePlateEnabled`, `analyzeBodyEnabled` |
| **[ ] Enable WhatsApp Cloud API** | **Optional** | `MESSAGING_PROVIDER`, `WHATSAPP_ACCESS_TOKEN`, `WHATSAPP_PHONE_NUMBER_ID` |
| **[ ] Enable Twilio SMS** | **Optional** | `MESSAGING_PROVIDER`, `MESSAGING_API_KEY`, `TWILIO_*` |
| Primary channel (if both enabled) | **Optional** | `MESSAGING_PROVIDER` = `whatsapp` or `sms` |

If neither WhatsApp nor SMS is enabled, API messaging stays **mock** (no server-side delivery). **Device WhatsApp** (`wa.me` draft in the customer’s app) is still available on mobile and web queue when WhatsApp Cloud API is **not** configured and a **10-digit customer phone** was saved at wash entry; clients read `GET /api/v1/messaging/capabilities` (authenticated) for `whatsAppApi` / `smsApi`. You do not need `EXPO_PUBLIC_WHATSAPP_ENABLED` or `VITE_WHATSAPP_ENABLED`.

Output files:

- `packages/api/.env`
- `packages/mobile/.env`
- `packages/web/.env`

---

## Chronological procedure (local)

### Phase A — Gather prerequisites

| Step | Required? | Action |
|------|-----------|--------|
| **A.1** | **Optional** | Plate Recognizer / Hugging Face (only if enabling external AI later) |
| **A.2** | **Required** | JWT secrets (wizard can generate) |
| **A.3** | **Optional** | AWS account for S3 / cloud paths |
| **A.4** | **Required** | Node 20+, npm 10+, Git |
| **A.4b** | **Optional** | JDK + Android Studio — only for native mobile builds |
| **A.5** | **Optional** | Terraform, SAM CLI, EAS CLI — cloud deploy only |

### Phase B — Clone and install

| Step | Required? | Action |
|------|-----------|--------|
| **B.1** | **Required** | Clone repository |
| **B.2** | **Required** | `npm run setup` |
| **B.3** | **Recommended** | Complete configure wizard (secrets & optional messaging) |
| **B.4** | **Required** | Confirm `packages/api/.env` exists |

### Phase C — AWS infrastructure

**Optional** for localhost-only development. **Required** for production-like mobile + cloud API.

| Step | Required? | Action |
|------|-----------|--------|
| **C.0** | **Optional** (before Terraform/SAM) | `aws sso login --profile <your-profile>` then set `AWS_PROFILE` in the same shell — [aws-deployment.md](aws-deployment.md#operator-credentials-terraform-and-sam-cli) |
| **C.1** | **Optional** | `cd infra/terraform` → `terraform init` |
| **C.2** | **Optional** | `terraform plan` (add `-out=tfplan` if you need a fixed plan for later apply) — [aws-deployment.md § Plan and apply](aws-deployment.md#plan-and-apply) |
| **C.3** | **Optional** | `terraform apply` with same `-var` flags, or `terraform apply tfplan` if you used `-out` |
| **C.4–C.5** | **Optional** | SAM Discovery deploy + seed tenant (serverless Lambda) |
| **C.6** | **Optional** | Custom discovery domain |
| **C.7** | **Required** (prod) | Secrets Manager for deployed API |
| **C.8** | **Required** (prod) | SAM API: `infra/api` build + deploy — [serverless-api-deployment.md](serverless-api-deployment.md) |
| **C.9** | **Required** (prod) | Seed tenant row with `apiBaseUrl` = SAM API output |

*Local shortcut:* skip C.4–C.6; use API monolith discovery (`DISCOVERY_TENANTS_JSON` / bootstrap seed). **Not for production mobile.**

### Phase D — Local backing services

**All optional.**

| Step | Action |
|------|--------|
| **D.1** | **Optional** — PostgreSQL + `DATABASE_URL` |
| **D.2** | **Optional** — LocalStack (`AWS_ENDPOINT_URL`) |

No Redis or separate AI worker — analysis runs inside the API.

### Phase E — API environment

| Step | Required? | Action |
|------|-----------|--------|
| **E.1** | **Required** | `packages/api/.env` via wizard or manual — see [requirements.md](requirements.md) |
| **E.2** | **Required** | `JWT_SECRET`, `JWT_REFRESH_SECRET`, `AWS_REGION`, `AWS_S3_BUCKET` |
| **E.3** | **Optional** | Cognito vars from Terraform |
| **E.4** | **Optional** | `PROVISION_WEBHOOK_SECRET` |
| **E.5** | **Optional** | Local AWS credentials or LocalStack |
| **E.6** | **Optional** | Discovery seed / `DISCOVERY_TENANTS_JSON` |

### Phase F — Start services

| Step | Required? | Action |
|------|-----------|--------|
| **F.1** | **Required** | `npm run api:dev` |
| **F.2** | **Required** | No missing-env startup error |
| **F.3** | **Required** | `GET http://127.0.0.1:3000/api/v1/health` → `200` |
| **F.4** | **Optional** | `npm run web:dev` |

### Phase G — Mobile

**Optional** — see [mobile-android.md](mobile-android.md).

### Phase H — Cognito users

**Optional** — required for Cognito sign-in path. See [`../USER_ENROLLMENT_AND_RBAC.md`](../USER_ENROLLMENT_AND_RBAC.md).

### Phase I — Production

| Step | Action |
|------|--------|
| **I.1** | [production-release.md](production-release.md) checklist (R1–R9) |
| **I.2** | Serverless API: [serverless-api-deployment.md](serverless-api-deployment.md) |
