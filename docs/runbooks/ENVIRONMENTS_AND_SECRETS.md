# Environments and secrets baseline

**Maps to:** Phase P0.2–P0.4 in the gap-closure master plan.

## Accounts and stages

| Stage    | Typical use                                      | Notes |
|----------|---------------------------------------------------|-------|
| `dev`    | Engineers, local/mock AWS                        | Fake keys acceptable in private sandboxes |
| `staging`| UAT, Cognito sandbox pool, staged RDS replica    | Parity checks before prod rollout |
| `prod`   | Operators and installers                         | KMS keys segregated per stage recommendation |

Operational detail (exact AWS account topology) is deployment-specific — record account IDs and role ARNs in your internal wiki when accounts are allocated.


## Secret storage

- **Use AWS Secrets Manager or SSM Parameter Store** (`SecureString`) for JWT signing material, RDS credentials, third-party API tokens, Firebase keys, WhatsApp/Twilio credentials, and Android release keystore payloads.
- **Never** bake secrets into the mobile APK/AAB payload except non-sensitive values (public Cognito User Pool Id, Cognito Region, API base URL, optional web client Id).

## APK / mobile surface

Configurable at **build time** via Flutter `--dart-define` (see `scripts/flutter-build-release-apk.ps1`):

| Variable | Sensitive? |
|----------|------------|
| `DISCOVERY_BASE_URL` | No (URL only) — **required** for production install builds |
| `API_BASE_URL` | No — dev default only; production resolves via Discovery |
| `PRODUCTION_INSTALL` | No — toggles dev presets off |

All signing keys (release keystore, passphrase) SHALL live only in Secrets Manager / CI secret stores.

## API server

| Variable                         | Sensitive? |
|----------------------------------|-----------|
| `JWT_SECRET`, `JWT_REFRESH_SECRET` | Yes |
| `COGNITO_USER_POOL_ID`, `COGNITO_REGION`, `COGNITO_APP_CLIENT_IDS` | Mostly no — pool id is public; protect admin APIs separately |
| `PROVISION_WEBHOOK_SECRET`        | Yes — shared secret for Cognito provisioning webhook/Lambda callers |
"UserId": "AROAY7XUAN5EYZJAQCK57:sreenathk",
    "Account": "617913282377",
    "Arn": "arn:aws:sts::617913282377:assumed-role/AWSReservedSSO_AdminAccess_72874ff1595cf8f7/sreenathk"
Automated **secret scanning** (GitHub Advanced Security or gitleaks) should run on every PR alongside CI.
