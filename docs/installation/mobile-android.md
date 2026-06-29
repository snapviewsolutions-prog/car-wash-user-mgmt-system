# Mobile installation (Android)

**Optional** unless you develop or ship the Flutter app (`apps/flutter_app`). The API and web admin do not require Android tooling.

Stack: **Flutter** (Dart).

For full APK build steps see **[apk-generation.md](apk-generation.md)**.

---

## Architecture (device flow)

1. User enters **enterprise ID** (+ install code on first device).
2. App calls Discovery `POST /discovery/resolve` (or `/discovery/activate`) → `apiBaseUrl`, subscription, branding.
3. Config stored in **Flutter secure storage**.
4. **App lock** (biometric / PIN) gates access.

Production discovery URL is baked at build time: `DISCOVERY_BASE_URL` (e.g. `https://discovery.carwashplatform.com/prod`).

---

## Prerequisites

| Item | Required? |
|------|-----------|
| [setup-and-configure.md](setup-and-configure.md) | **Required** — API reachable from device/emulator |
| Flutter SDK + Android SDK | **Required** |
| Android Studio | **Optional** — emulator and IDE |
| Production Discovery + client API | **Required** for field release |

**Emulator API URL:** `http://10.0.2.2:8080` → host `localhost:8080`

---

## Method A — `flutter run` (fastest)

```powershell
cd apps\api_server
dart run bin/server.dart
```

In another terminal:

```powershell
cd apps\flutter_app
flutter pub get
flutter run
```

Use **developer discovery presets** on the Activate screen (debug/profile builds only):

- Enterprise ID: `demo-enterprise`
- Install code: `DEMO-INSTALL`

Discovery calls go to `{apiBaseUrl}/discovery/activate` on the Dart API.

---

## Method B — Local release APK

```powershell
.\scripts\flutter-build-release-apk.ps1
adb install -r apps\flutter_app\build\app\outputs\flutter-apk\app-release.apk
```

---

## Method C — Production field APK

```powershell
.\scripts\flutter-build-release-apk.ps1 `
  -ProductionInstall `
  -DiscoveryBaseUrl "https://discovery.carwashplatform.com/prod"
```

See [apk-generation.md § Production platform](apk-generation.md#production-platform-standalone) and [production-sam-deployment.md](production-sam-deployment.md).

---

## Optional — SAM local discovery

1. `cd infra/discovery/lambda; npm install; cd ..; sam build; sam local start-api`
2. Dev build discovery URL: `http://10.0.2.2:3000`
3. Seed `demo-enterprise` in local DynamoDB or point at a dev table

See [`../../infra/discovery/README.md`](../../infra/discovery/README.md).

---

## Post-install (device)

| Step | Required? |
|------|-----------|
| Setup + enterprise activation | **Required** |
| App lock enrollment | **Required** |
| Staff sign-in | **Required** for operational use |
| Smoke steps | **Recommended** — [`../SmokeTestProcedure.md`](../SmokeTestProcedure.md) |
