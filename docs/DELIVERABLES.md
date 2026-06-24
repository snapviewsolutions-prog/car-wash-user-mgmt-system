# Release deliverables pack (Phase 11.4)

## Artifacts per release tag `vX.Y.Z`

| Artifact | Path / location |
|----------|-----------------|
| Android APK | `CarWash-{version}-{build}.apk` (from EAS or `./gradlew assembleRelease`) |
| SHA-256 checksum | `CarWash-{version}-{build}.apk.sha256` |
| Release notes | `CHANGELOG.md` (root or `packages/mobile/CHANGELOG.md`) |
| Staging API pointer | `STAGING_API_URL` in this file or customer runbook |
| Smoke test | [`docs/SmokeTestProcedure.md`](SmokeTestProcedure.md) |
| Privacy handling | [`docs/PrivacyDataHandling.md`](PrivacyDataHandling.md) |
| IT credential handoff | Separate secure channel — never in APK |

## Staging API (example)

```
https://api.staging.example.com/api/v1
```

## Sign-off checklist

| Item | Owner | Done |
|------|-------|------|
| Golden-path UAT (supervisor + retention) | QA | ☐ |
| Design parity (`DESIGN_PARITY_CHECKLIST.md`) | UX + QA | ☐ |
| OWASP internal review | Security | ☐ |
| APK checksum published | Release eng | ☐ |
| No staging secrets in production build | Release eng | ☐ |

## Build commands

```bash
# EAS (recommended)
cd packages/mobile
npx eas build --profile production --platform android

# Local Gradle (after expo prebuild)
cd packages/mobile/android
./gradlew assembleRelease
```

## Optional distribution (P11.5)

- Firebase App Distribution or Play Internal Testing track — document tester emails outside this repo.
