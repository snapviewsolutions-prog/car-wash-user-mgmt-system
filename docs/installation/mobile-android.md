# Mobile installation (Android)

**Optional** unless you develop or ship the `@carwash/mobile` app. The API and web admin do not require Android tooling.

Stack: Expo SDK 56 + React Native.

---

## Architecture (Required flow on device)

1. User enters **tenant code** (Setup screen).
2. App calls Discovery `POST /resolve` → `apiBaseUrl`, Cognito IDs.
3. Config stored in **Expo SecureStore**.
4. **App lock** (biometric / PIN) gates access.

Production resolve URL (platform-wide): `https://discovery.carwashplatform.com/resolve`

---

## Prerequisites

| Item | Required? |
|------|-----------|
| Phases A–F in [setup-and-configure.md](setup-and-configure.md) | **Required** — API reachable from device/emulator |
| Expo Go or native build | **Required** (pick a method below) |
| Android Studio + JDK | **Optional** — Methods B, C, E only |
| Expo / EAS account | **Optional** — Method D (cloud APK) only |
| Customer phone at wash entry | **Optional** — enables queue **WhatsApp** (`wa.me`) when Cloud API is off; no extra mobile env flag |

**Emulator API URL:** `http://10.0.2.2:3000` → host `localhost:3000`

---

## Method A — Expo Go / Metro (fastest)

**Optional tooling:** no Android Studio.

```bash
npm run mobile:dev
```

- Scan QR with Expo Go, or press `a` for emulator.
- **Optional:** monolith discovery — API `DISCOVERY_TENANTS_JSON` or [`seedDiscovery`](../../packages/api/src/bootstrap/seedDiscovery.ts).

| Target | API URL |
|--------|---------|
| Android emulator | `http://10.0.2.2:3000` |
| Physical device | Host LAN IP (`ipconfig` / `ifconfig`) |

**Optional — SAM local discovery:**

1. `cd infra/discovery && npm install --prefix lambda/resolveTenant && sam build && sam local start-api`
2. Dev Setup override: `http://10.0.2.2:3000/resolve`

See [`../../infra/discovery/README.md`](../../infra/discovery/README.md) for deploy parameters and seeding.

---

## Method B — Native debug (`expo run:android`)

**Optional:** Android Studio / JDK recommended.

```powershell
cd packages\mobile
npx expo run:android
```

Creates/updates `packages/mobile/android/` and installs debug APK.

---

## Method C — Android Studio

**Optional** — full IDE workflow. See [android-studio.md](android-studio.md).

---

## Method D — EAS Build (production APK)

**Optional** for local dev; **Required** for typical field release.

**Required (prod):** Expo account, live Discovery + API, tenant seeded, Cognito users.

```bash
cd packages/mobile
npx eas build --profile production --platform android
```

| Profile | Use |
|---------|-----|
| `development` | Internal dev |
| `preview` | UAT |
| `production` | Field release |

---

## Method E — Local Gradle release

**Optional** — local signed release without EAS.

```bash
cd packages/mobile/android
./gradlew assembleRelease   # Windows: .\gradlew.bat assembleRelease
```

See [`../DELIVERABLES.md`](../DELIVERABLES.md).

---

## Post-install (device)

| Step | Required? |
|------|-----------|
| Setup + tenant code | **Required** |
| App lock enrollment | **Required** |
| Cognito sign-in | **Optional** (if using Cognito; else kiosk path) |
| Smoke steps 4–7 | **Recommended** — [`../SmokeTestProcedure.md`](../SmokeTestProcedure.md) |
