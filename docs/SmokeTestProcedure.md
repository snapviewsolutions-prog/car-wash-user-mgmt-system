# Smoke test procedure (release)

1. **Health:** `GET /api/v1/health` → 200.
2. **Kiosk login:** `POST /api/v1/auth/kiosk` with outlet PIN → access token.
3. **Create wash:** `POST /api/v1/washes` → wash id.
4. **Supervisor (mobile):** Start onboarding → capture six segments → scratch → sign-off.
5. **Complete wash:** transition to `Completed` → notification attempt logged.
6. **Retention:** `POST /api/v1/retention/reconcile` (scheduler secret or org-admin) → `{ archivedCount }` JSON.
7. **APK:** install build → app lock → main queue loads with black/gold theme.

Record `X-Request-Id` from any failing response for log correlation.
