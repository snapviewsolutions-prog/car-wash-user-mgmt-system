# Requirements — required vs optional

Use this page as the single reference for what you **must** have vs what you can **skip** when installing the Car Wash Platform.

Secrets: development → `packages/api/.env`; production → AWS Secrets Manager / SSM ([`../runbooks/ENVIRONMENTS_AND_SECRETS.md`](../runbooks/ENVIRONMENTS_AND_SECRETS.md)).

---

## Tools

### Required (local API + scripts)

| Tool | Min version | Purpose |
|------|-------------|---------|
| **Node.js** | 20.x | API, web, setup scripts |
| **npm** | 10.x | Workspaces, `npm run setup` |
| **Git** | Recent | Clone repository |

### Optional (by feature)

| Tool | When needed | Skip if |
|------|-------------|---------|
| **Docker** | Optional Postgres or LocalStack | Using in-memory DB + real AWS S3 or LocalStack not needed |
| **Java JDK** | 17+ | Native Android builds (`expo run:android`, Gradle) | Only using Expo Go / `npm run mobile:dev` |
| **Android Studio** | Emulator, SDK, Gradle UI | Not building or debugging native Android |
| **AWS CLI v2** | Terraform/SAM operator auth, seed Discovery, stack outputs | Localhost-only with API discovery seed |
| **Terraform** | ≥ 1.5 | Provision Cognito + optional S3 (`infra/terraform`); **does not** provision EC2/API compute | Not deploying AWS infra |

For Terraform/SAM from your machine: configure **SSO or access keys** and set `AWS_PROFILE` (Terraform often fails if only the CLI `[default]` `login_session` is set). See [aws-deployment.md § Operator credentials](aws-deployment.md#operator-credentials-terraform-and-sam-cli).
| **AWS SAM CLI** | Deploy / local Discovery API | Using monolith discovery (`DISCOVERY_TENANTS_JSON`) |
| **jq** | `infra/discovery/scripts/seed-tenant.sh` | Seeding tenants via AWS Console only |
| **Expo / EAS CLI** | Cloud APK builds | Not producing release APKs |

Discovery Lambda: run `npm install --prefix infra/discovery/lambda/resolveTenant` before `sam build` (SAM needs `esbuild` in `dependencies`). See [`../../infra/discovery/README.md`](../../infra/discovery/README.md).

---

## API environment variables

Validated at startup by [`packages/api/src/config/env.ts`](../../packages/api/src/config/env.ts).

### Required — API always exits if missing

| Variable | Notes |
|----------|--------|
| `JWT_SECRET` | Access token signing |
| `JWT_REFRESH_SECRET` | Refresh token signing (must differ from `JWT_SECRET`) |
### Required — when running `api:dev` (`NODE_ENV` ≠ `test`)

| Variable | Notes |
|----------|--------|
| `AWS_REGION` | e.g. `ap-south-1` |
| `AWS_S3_BUCKET` | Private bucket for wash images |

Not required when `NODE_ENV=test` (Jest uses in-memory storage).

### Optional — messaging (defaults to mock)

| Variable | When to set |
|----------|-------------|
| `MESSAGING_PROVIDER` | `mock` (default), `whatsapp`, or `sms` |
| `MESSAGING_API_KEY` | Twilio auth token when using SMS |
| `WHATSAPP_ACCESS_TOKEN` | Meta token when using WhatsApp |
| `WHATSAPP_PHONE_NUMBER_ID` | WhatsApp Cloud API phone number ID |
| `TWILIO_ACCOUNT_SID` | SMS |
| `TWILIO_FROM_NUMBER` | SMS |
| `MESSAGING_WEBHOOK_SECRET` | Inbound provider webhooks |

If WhatsApp or SMS is enabled but credentials are incomplete, the API **falls back to mock** (logged only).

**Device WhatsApp (no Cloud token):** When WhatsApp Cloud API is not configured, outlet mobile and web UIs can open a `wa.me` link with a pre-filled pickup message if the customer **phone** was stored on the wash (10 digits, not walk-in sentinel). Apps call **`GET /api/v1/messaging/capabilities`** (Bearer auth) and use `whatsAppApi: false` to enable that path.

Configure interactively: `npm run configure` — see [setup-and-configure.md](setup-and-configure.md).

### Optional — Cognito / auth

| Variable | Purpose |
|----------|---------|
| `COGNITO_USER_POOL_ID` | RS256 JWT verification |
| `COGNITO_REGION` | Same as pool region |
| `COGNITO_APP_CLIENT_IDS` | Validate `aud` |
| `PROVISION_WEBHOOK_SECRET` | Cognito post-confirmation → internal provision API |

Kiosk demo login works without Cognito for early UI testing.

### Optional — data stores

| Variable | Purpose |
|----------|---------|
| `DATABASE_URL` | PostgreSQL; omit for in-memory seed DB |
| `AWS_S3_KEY_PREFIX` | Key namespace inside bucket |
| `AWS_ENDPOINT_URL` | LocalStack / MinIO |
| `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` | Local dev only; use IAM role in prod |

### Optional — discovery (monolith mode)

| Variable | Purpose |
|----------|---------|
| `DISCOVERY_TENANTS_JSON` | API-hosted tenant registry |
| `DISCOVERY_PUBLIC_BASE_URL` | Discovery base URL |
| `DISCOVERY_ADMIN_SECRET` | Admin discovery APIs |

### Optional — operations / demo

| Variable | Default | Purpose |
|----------|---------|---------|
| `PORT` | `3000` | API listen port |
| `NODE_ENV` | `development` | |
| `KIOSK_ACCESS_PIN` | `7864` | Outlet kiosk PIN |
| `KIOSK_AGENT_EMAIL` | demo email | Kiosk user |
| `RETENTION_SCHEDULER_SECRET` | — | Retention reconcile endpoint |
| `TENANCY_ONBOARDING_TOKEN` | — | Tenant onboarding admin |
| `AI_QUEUE_CONCURRENCY` | `2` | In-process stub body queue when `analyzeBodyEnabled` |
| `TENANT_REGISTRY_TABLE` | — | DynamoDB table (Lambda prod) for tenant policy |
| `TENANT_REGISTRY_TENANT_ID_INDEX` | `TenantIdIndex` | GSI name on tenant registry |
| `PLATERECOGNIZER_TOKEN` | — | Future real plate provider |
| `HUGGINGFACE_API_KEY` | — | Future real body AI |

### Tenant policy (DynamoDB discovery row)

| Field | Default | Purpose |
|-------|---------|---------|
| `analyzePlateEnabled` | `false` | Plate scan API; manual entry when off |
| `analyzeBodyEnabled` | `false` | Body/scratch stub pipeline; S3 upload always when capturing |

---

## Third-party accounts

### Required (cloud production)

| Service | Notes |
|---------|--------|
| **AWS** | S3 (images), Cognito, SAM Discovery + SAM API Lambda |

### Optional

| Service | Env variables | Notes |
|---------|---------------|--------|
| **WhatsApp Cloud API** | `MESSAGING_PROVIDER=whatsapp`, `WHATSAPP_ACCESS_TOKEN`, `WHATSAPP_PHONE_NUMBER_ID` | Server-automated pickup messages |
| **WhatsApp (device only)** | _(none — omit Cloud vars or leave incomplete)_ | Queue / completion flow opens `wa.me` when `whatsAppApi` is false and phone on file |
| **Twilio SMS** | `MESSAGING_PROVIDER=sms`, `MESSAGING_API_KEY`, `TWILIO_*` | SMS notifications |
| **AWS account** | S3, optional Cognito / Discovery | Required for cloud deploy; optional for local if using real S3 bucket |
| **Expo account** | — | Optional; only for EAS builds |

---

## Client environment (optional)

### Mobile (`packages/mobile/.env`)

| Variable | Required? | Purpose |
|----------|-----------|---------|
| Tenant API / Cognito URLs | **No** | Resolved at runtime via Discovery |
| ~~`EXPO_PUBLIC_WHATSAPP_ENABLED`~~ | **Unused** | Removed; queue WhatsApp uses API capabilities + customer phone |

### Web (`packages/web/.env`)

| Variable | Required? | Purpose |
|----------|-----------|---------|
| `VITE_API_PROXY_TARGET` | **Optional** | Dev proxy (default `http://127.0.0.1:3000`) |
| `VITE_API_BASE` | **Optional** in dev | Required at **production** static build time |
| ~~`VITE_WHATSAPP_ENABLED`~~ | **Unused** | Removed; same behavior as mobile |

---

## Checklists

### Development — minimum (API + optional mobile)

- [ ] **Required:** Node 20, npm 10, Git
- [ ] **Required:** `packages/api/.env` with JWT secrets, AWS region + bucket
- [ ] **Required:** `npm run api:dev` healthy at `/api/v1/health`
- [ ] **Optional:** Messaging (WhatsApp / SMS) via `npm run configure`
- [ ] **Optional:** `npm run web:dev`, `npm run mobile:dev`
- [ ] **Optional:** Cognito, Postgres, SAM Discovery

### Production — minimum field release

- [ ] **Required:** AWS prod account, API compute + IAM role, S3, Secrets Manager secrets (§ API required vars)
- [ ] **Required:** Discovery tenant row with HTTPS `apiBaseUrl`
- [ ] **Required:** Production APK + smoke tests — [production-release.md](production-release.md)
- [ ] **Optional:** RDS (`DATABASE_URL`), live messaging, web admin static host
