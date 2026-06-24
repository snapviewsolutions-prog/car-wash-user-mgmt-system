# Threat model: biometric + local PIN (Phase 5)

## Scope

Mobile app-open gate (`AppLockScreen`) before outlet workflows.

## Assumptions

1. **Biometric unlock is UX-only** — it does not replace server-side session validation. API calls still require a valid access token; refresh obeys Cognito/API TTL policies.
2. **Local PIN vault** protects stored refresh/access tokens on device using `expo-secure-store` + derived PIN hash (PBKDF2-style layered SHA256 in v1).
3. **Kiosk PIN** (`POST /api/v1/auth/kiosk`) remains a separate server-side shared secret for staff terminals — not the app-lock PIN.

## Threats and mitigations

| Threat | Mitigation |
|--------|------------|
| Device theft with valid tokens in SecureStore | App lock required after install; PIN backoff after 5 failures |
| Brute-force local PIN | Exponential lockout (`lockUntil`); max 8 digit PIN |
| Biometric spoof on rooted device | Fallback PIN; server revokes refresh tokens on logout |
| Cross-tenant storage via API | `resolveStorageContext` enforces `customer_id` claim (Phase 2) |
| Stale Cognito access token | Mobile refresh path + 401 handling; tokens not logged |

## Residual risks

- Rooted devices may extract SecureStore contents — enterprise MDM recommended for high-threat deployments.
- v1 PIN derivation uses expo-crypto digests, not hardware-backed PBKDF2 — upgrade path: Android Keystore wrapping in Phase 10 hardening.

## Session vault (zero build-time secrets)

- Tenant API URL and Cognito metadata come from **Discovery API** or onboarding QR at setup — not from the APK bundle.
- JWT access/refresh tokens are stored with **SecureStore `requireAuthentication`** and are only read after **expo-local-authentication** or PIN success (`releaseSessionTokens`).
- App backgrounding clears the in-memory session cache and returns to the lock screen.

## Token policy (P5.3)

- Legacy API JWT: 24h access / 30d refresh (existing `AuthService`).
- Cognito: pool token validity configured in Terraform (`access_token_validity` 60 minutes).
- Mobile MUST re-authenticate with Cognito when refresh fails offline beyond policy — document in runbooks.
