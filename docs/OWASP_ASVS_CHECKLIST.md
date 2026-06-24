# OWASP ASVS checklist (Phase 10.1)

Internal review against [OWASP ASVS 4.0](https://owasp.org/www-project-application-security-verification-standard/) — API + mobile shell.

| ID | Control | Status | Notes |
|----|---------|--------|-------|
| V2.1 | Password/PIN storage | Partial | Local PIN via PBKDF2 (`pinVault.ts`); Cognito handles server passwords |
| V2.2 | Session management | Done | JWT + refresh; Cognito RS256 path |
| V2.4 | Credential recovery | N/A | Admin-provisioned users |
| V3.4 | Server-side access control | Done | `roleGuard`, `tenantIsolationMiddleware` |
| V4.1 | Input validation | Done | Zod `validationPipe` on mutating routes |
| V5.1 | Output encoding | Done | JSON API; no HTML rendering |
| V7.1 | Log injection / secrets | Done | `StructuredLogger` redaction |
| V8.1 | Sensitive data retention | Done | P8 retention clock + damage-evidence exemption (ADR-0002) |
| V9.1 | Communications | Partial | TLS required in production install wizard |
| V11.1 | Business logic | Done | Checksum validation, dedupe, coverage gate |
| V13.1 | API abuse | Partial | HF rate limiter in ai-service; add API GW throttling in prod |
| V14.4 | HTTP security headers | Open | Add Helmet at reverse proxy |

Sign-off: __________________ Date: __________
