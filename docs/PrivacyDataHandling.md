# Privacy & data handling

- **Tenancy:** `customer_id` from authenticated identity; cross-tenant access returns 403.
- **Media:** Stored in customer-scoped S3 prefixes; deleted per retention policy (ADR-0002).
- **Damage evidence:** Exempt from automatic deletion until legal process defines otherwise.
- **Logs:** Structured JSON; secrets and 10-digit phone patterns redacted.
- **APK:** Contains only public config (API URL, Cognito pool id if used) — no server secrets.

Contact your DPO for jurisdiction-specific DPAs.
