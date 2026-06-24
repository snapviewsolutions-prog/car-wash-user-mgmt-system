# Phase gap analysis (P0–P11)

Status as of implementation pass against [`GAP_CLOSURE_AND_APK_DELIVERABLE_MASTER_PLAN.md`](GAP_CLOSURE_AND_APK_DELIVERABLE_MASTER_PLAN.md).

| Phase | Status | Gaps closed in this pass |
|-------|--------|---------------------------|
| **P0** | Mostly done | CI, design-tokens, ADR-0001, gitleaks. **Open:** formal env runbooks (P0.2), full IaC env segregation. |
| **P1** | Core done | Cognito TF skeleton, dual auth, claims tests. **Open:** P1.4 live post-confirmation Lambda wiring to provision API. |
| **P2** | Core done | `resolveStorageContext`, tenant S3 provider. **Open:** P2.4 Cognito Identity Pool + STS (documented in infra README). |
| **P3** | Hybrid | SQL migrations + dual-mode repos when `DATABASE_URL` set. **Open:** P3.3 Athena/parquet export job. |
| **P4** | Done | Installation + bootstrap screens, tenancy APIs, tests. |
| **P5** | Done | App lock, PIN vault, threat model doc. Keystore hardening deferred to P10. |
| **P6** | Done | Supervisor navigator, plates, vehicle profiles, scratch/treatment/sign-off. Camera still mock base64 in demo path. |
| **P7** | Done | Messaging adapter, notification attempts, supervisor failover queue, auto-complete hook. |
| **P8** | Core done | Treatment-anchored retention clock + tests. **Closed:** ADR-0002 policy, scheduler secret route, RDS `reconcileOrphans`, EventBridge TF skeleton. |
| **P9** | Was partial | **Closed:** prior-capture coverage, AI metadata S3, Bull DLQ, offline segment drain, aligned queue retries. |
| **P10** | Was missing | **Closed:** structured request logging, OWASP checklist, design parity checklist, Maestro happy-path skeleton. |
| **P11** | Was missing | **Closed:** `eas.json`, splash/status bar (P11.6), `DELIVERABLES.md`, release workflow skeleton. |

## Remaining optional / ops work

- Wire Cognito post-confirmation Lambda (P1.4) when `provision_api_base_url` is set in Terraform.
- Run `eas build --profile production` with signing secrets in CI/Secrets Manager (P11.2).
- Percy/Chromatic or Maestro screenshot CI upload (P10.2 full automation).
- Grafana dashboards for ai-service (P9.5 ops, not code).

## Verification

```bash
npm run typecheck
npm run test
```

Scheduled retention (staging): `POST /api/v1/retention/reconcile` with `X-Retention-Scheduler-Secret` or org-admin JWT.
