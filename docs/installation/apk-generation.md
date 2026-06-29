# APK generation — developer and production platforms

Two **standalone** guides for building the Flutter Android package (`apps/flutter_app`). Each section can be followed independently.

| Section | Audience | Output |
|---------|----------|--------|
| [Developer platform](#developer-platform-standalone) | Engineers on workstations / emulators | Debug or unsigned release APK for local testing |
| [Production platform](#production-platform-standalone) | Release engineering / field rollout | Signed release APK for installer devices |

No tenant secrets belong in the APK. Enterprise activation happens at install time via Discovery ([`production-sam-deployment.md`](production-sam-deployment.md)).

---

# Developer platform (standalone)

Complete guide for building and running the mobile app during development. No production signing or Discovery custom domain required.

## Prerequisites

| Tool | Version | Verify |
|------|---------|--------|
| Flutter SDK | Stable channel | `flutter doctor` |
| Android SDK | Via Android Studio or cmdline-tools | `flutter doctor --android-licenses` |
| Dart API running locally | `apps/api_server` | `GET http://127.0.0.1:8080/health` |
| Docker (optional) | Postgres + MinIO | `.\scripts\setup.ps1` |

Install dependencies once:

```powershell
cd d:\Github\carwashapp
.\scripts\setup.ps1
```

## Step 1 — Start the API

```powershell
cd apps\api_server
dart run bin/server.dart
```

| Target device | API URL preset |
|---------------|----------------|
| Android emulator | `http://10.0.2.2:8080` |
| Physical device (same LAN) | `http://<PC-LAN-IP>:8080` |
| Desktop / iOS simulator | `http://127.0.0.1:8080` |

## Step 2 — Run debug on device (fastest iteration)

```powershell
cd apps\flutter_app
flutter pub get
flutter run
```

The app shows **developer discovery presets** on the Activate screen (`InstallMode.showDeveloperPresets` is true in debug/profile builds).

Use defaults for local monolith discovery:

- Enterprise ID: `demo-enterprise`
- Install code: `DEMO-INSTALL`

Discovery calls go to `{apiBaseUrl}/discovery/activate` on the Dart API.

## Step 3 — Build a developer release APK (unsigned / debug-signed)

The project currently signs release builds with the **debug keystore** ([`apps/flutter_app/android/app/build.gradle.kts`](../../apps/flutter_app/android/app/build.gradle.kts)) so `flutter build apk --release` works without a release keystore. Suitable for internal dev only.

### Option A — Script with local API default

```powershell
.\scripts\flutter-build-release-apk.ps1
```

Default dart-defines: `API_BASE_URL=http://10.0.2.2:8080`

### Option B — Explicit API URL

```powershell
.\scripts\flutter-build-release-apk.ps1 -ApiBaseUrl "http://192.168.1.50:8080"
```

### Option C — Raw Flutter command

```powershell
cd apps\flutter_app
flutter build apk --release --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

### Output location

```
apps\flutter_app\build\app\outputs\flutter-apk\app-release.apk
```

## Step 4 — Install on emulator or device

```powershell
adb install -r apps\flutter_app\build\app\outputs\flutter-apk\app-release.apk
```

Or drag the APK to the emulator window.

## Step 5 — Developer verification

1. Open app → **Activate** → **First setup**
2. Confirm **Developer discovery URL** section is visible
3. Enter `demo-enterprise` / `DEMO-INSTALL` → **Activate & continue**
4. Complete app lock enrollment
5. Sign in and load the queue

Smoke reference: [`../SmokeTestProcedure.md`](../SmokeTestProcedure.md) steps 4–7.

## Developer platform checklist

- [ ] `flutter doctor` shows no blocking Android issues
- [ ] API health check passes
- [ ] `flutter run` or dev APK activates against local discovery
- [ ] No production signing keys on developer machines

---

# Production platform (standalone)

Complete guide for field-ready APKs used by car-wash operators. Assumes Discovery SAM and client API are already deployed ([`production-sam-deployment.md`](production-sam-deployment.md)).

## Prerequisites

| Requirement | Notes |
|-------------|-------|
| Discovery HTTPS URL | e.g. `https://discovery.carwashplatform.com/prod` |
| Tenant seeded in DynamoDB | `enterpriseId`, `installCodeHash`, `apiBaseUrl` |
| Client API live over HTTPS | Matches `apiBaseUrl` in registry |
| **Release signing keystore** | Required for Play Store or trusted field install |
| Flutter stable on build host | CI runner or secured release workstation |

Production builds set `PRODUCTION_INSTALL=true`, which hides developer URL presets on the Activate screen.

## Step 1 — Create the production signing keystore (one-time)

Generate an upload/release keystore **once**. Store the keystore file and passwords in AWS Secrets Manager or your CI secret store — never in git.

```powershell
keytool -genkeypair -v `
  -keystore carwash-release.keystore `
  -alias carwash `
  -keyalg RSA `
  -keysize 2048 `
  -validity 10000 `
  -storetype PKCS12
```

Record:

| Secret | Example env name |
|--------|------------------|
| Keystore file | `carwash-release.keystore` (binary in CI) |
| Store password | `RELEASE_STORE_PASSWORD` |
| Key alias | `RELEASE_KEY_ALIAS` (e.g. `carwash`) |
| Key password | `RELEASE_KEY_PASSWORD` |

Back up the keystore offline. Losing it prevents updating the same Play Store listing.

## Step 2 — Wire signing into Gradle

Create `apps/flutter_app/android/key.properties` (**gitignored**):

```properties
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=carwash
storeFile=../../carwash-release.keystore
```

Update `apps/flutter_app/android/app/build.gradle.kts` release block to load `key.properties` and set `signingConfig` for `release` (replace the debug signing placeholder before production rollout).

## Step 3 — Set production application ID (if needed)

In `build.gradle.kts`, set a unique `applicationId` per your Play Console listing (default: `com.carwash.flutter_app`).

## Step 4 — Build the production APK

Use the repo script with production install flags:

```powershell
cd d:\Github\carwashapp
.\scripts\flutter-build-release-apk.ps1 `
  -ProductionInstall `
  -DiscoveryBaseUrl "https://discovery.carwashplatform.com/prod"
```

This sets dart-defines:

| Define | Value |
|--------|-------|
| `PRODUCTION_INSTALL` | `true` |
| `DISCOVERY_BASE_URL` | Your Discovery base URL (include stage path) |
| `API_BASE_URL` | Fallback only; install-time activation overrides via Discovery |

Equivalent manual command:

```powershell
cd apps\flutter_app
flutter pub get
flutter build apk --release `
  --dart-define=PRODUCTION_INSTALL=true `
  --dart-define=DISCOVERY_BASE_URL=https://discovery.carwashplatform.com/prod
```

### CI build (GitHub Actions)

Extend [`.github/workflows/release-apk.yml`](../../.github/workflows/release-apk.yml) with:

- `PRODUCTION_INSTALL=true`
- `DISCOVERY_BASE_URL` from repository secret
- Release keystore from encrypted secret
- `key.properties` written at build time

## Step 5 — Generate checksum artifact

Per [`../DELIVERABLES.md`](../DELIVERABLES.md):

```powershell
$apk = "apps\flutter_app\build\app\outputs\flutter-apk\app-release.apk"
Get-FileHash $apk -Algorithm SHA256 | Format-List
```

Publish the hash alongside the APK for IT verification.

## Step 6 — Distribute and install

| Channel | Notes |
|---------|-------|
| Managed MDM | Push APK + document SHA-256 |
| Play Internal Testing | Upload signed AAB/APK |
| Sideload | USB / secure file share; enable “Install unknown apps” per device policy |

```powershell
adb install -r apps\flutter_app\build\app\outputs\flutter-apk\app-release.apk
```

## Step 7 — Production install flow (device)

1. Installer opens app → **FIRST-TIME ACTIVATION**
2. No developer URL section (production build)
3. Enter **Enterprise ID** and **Install code** from SnapView onboarding pack
4. App calls Discovery `POST /activate` → stores `apiBaseUrl` in SecureStore
5. Complete **app lock** (biometric / PIN)
6. Sign in with provisioned staff credentials

Additional devices: **Connect device** tab → scan owner QR or enter enterprise ID → Discovery `POST /resolve`.

## Step 8 — Production verification

| Check | Expected |
|-------|----------|
| Activate screen | No developer presets |
| Discovery | `POST /activate` succeeds for seeded enterprise |
| API | App reaches `apiBaseUrl` from activation payload |
| Security | No `JWT_SECRET`, DB passwords, or install codes in APK |
| Smoke | [`../SmokeTestProcedure.md`](../SmokeTestProcedure.md) full path |

## Production platform checklist

- [ ] Release keystore created and backed up
- [ ] Gradle release signing configured (not debug keys)
- [ ] APK built with `PRODUCTION_INSTALL=true` and correct `DISCOVERY_BASE_URL`
- [ ] SHA-256 checksum published
- [ ] Discovery tenant row live and `apiBaseUrl` correct
- [ ] Field smoke test on a physical device completed
- [ ] Signing secrets only in Secrets Manager / CI — not in repository

---

## Related docs

| Doc | Topic |
|-----|-------|
| [production-sam-deployment.md](production-sam-deployment.md) | Discovery SAM + client API deployment |
| [mobile-android.md](mobile-android.md) | Legacy Expo notes (stack migrated to Flutter) |
| [`../DELIVERABLES.md`](../DELIVERABLES.md) | Release artifact pack |
| [`../runbooks/ENVIRONMENTS_AND_SECRETS.md`](../runbooks/ENVIRONMENTS_AND_SECRETS.md) | Secret storage policy |
