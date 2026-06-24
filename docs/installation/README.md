# Installation documentation

All setup, prerequisites, mobile install, AWS deploy, and production release docs live in this folder.

For day-to-day commands after install, see [`../MONOREPO.md`](../MONOREPO.md).

---

## Legend

| Label | Meaning |
|-------|---------|
| **Required** | Needed for the stated scenario (local API, production, etc.). API **will not start** if a required env var is missing. |
| **Optional** | Safe to skip for local development or until you enable that feature. |

Canonical API env rules: [`packages/api/src/config/env.ts`](../../packages/api/src/config/env.ts).

---

## Documents

| Document | Contents |
|----------|----------|
| [**requirements.md**](requirements.md) | **Required vs optional** tools, accounts, and environment variables |
| [**setup-and-configure.md**](setup-and-configure.md) | `npm run setup`, `npm run configure` wizard, Phases A–F |
| [**mobile-android.md**](mobile-android.md) | Android / Expo install methods (**optional** unless you build mobile) |
| [**aws-deployment.md**](aws-deployment.md) | AWS split (Terraform vs SAM Discovery vs SAM API), SSO credentials, Cognito, S3 (**optional** for localhost-only dev) |
| [**serverless-api-deployment.md**](serverless-api-deployment.md) | **Production (recommended):** Lambda + HTTP API, tenant feature flags, S3 only recurring cost |
| [**ec2-api-deployment.md**](ec2-api-deployment.md) | **Deprecated:** t4g.micro + Docker + Cloudflare Tunnel |
| [**production-release.md**](production-release.md) | Production deploy procedure (R1–R9) |
| [**troubleshooting.md**](troubleshooting.md) | Verification checklist and common issues |

---

## Minimum local development (Required only)

1. **Required tools:** Node.js 20+, npm 10+, Git — see [requirements.md § Tools](requirements.md#tools).
2. **Required:** `npm run setup` then follow the configure wizard (or set `.env` manually).
3. **Required API env:** `JWT_SECRET`, `JWT_REFRESH_SECRET`, `AWS_REGION`, `AWS_S3_BUCKET` — see [requirements.md § API environment](requirements.md#api-environment-variables).
4. **Required:** `npm run api:dev` — body/plate analysis uses stubs unless tenant flags enable the pipeline.

**Optional** for the above path: messaging (WhatsApp/SMS), Cognito, PostgreSQL, web admin, Android Studio, AWS CLI, Terraform, SAM, EAS.

---

## Quick commands

```bash
npm run setup      # install deps + interactive configure wizard
npm run configure  # re-run wizard only (API messaging, secrets)
npm run api:dev    # API + in-process AI
npm run web:dev    # optional web admin
npm run mobile:dev # optional mobile (Expo)
```

Skip wizard during setup: `CARWASH_SKIP_CONFIGURE=1 npm run setup`
