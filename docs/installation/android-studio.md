# Android Studio and Gradle (optional)

**Optional** — only when using native Android builds ([mobile-android.md](mobile-android.md) Methods B, C, or E).

`@carwash/mobile` is Expo + React Native; Android Studio is used after `expo prebuild` generates `packages/mobile/android/`.

---

## Prerequisites

| Item | Required? |
|------|-----------|
| **Android Studio** (stable) + SDK + virtual device | **Required** for this path |
| **Node 20+** + `npm install` | **Required** |
| API on host | **Required** — emulator uses `http://10.0.2.2:3000` |

```powershell
cd packages\mobile
$env:EXPO_PUBLIC_API_URL = "http://10.0.2.2:3000"
```

Start API with **required** env vars ([requirements.md](requirements.md)); `NODE_ENV=test` is for Jest only.

---

## Option A — `expo run:android`

```powershell
cd packages\mobile
npx expo run:android
```

---

## Option B — Open in Android Studio

1. `npx expo prebuild --platform android --clean`
2. Android Studio → **Open** → `packages/mobile/android`
3. Gradle sync → select device → **Run**
4. **Optional:** `npx expo start` in another terminal for Fast Refresh

---

## Troubleshooting

| Symptom | Remedy |
|---------|--------|
| `JAVA_HOME is not set` | Set `JAVA_HOME` to Android Studio JBR, e.g. `C:\Program Files\Android\Android Studio\jbr` |
| App cannot reach API | Emulator: `10.0.2.2:3000`; USB device: host LAN IP |
| Cognito sign-in fails | **Optional** Cognito path — provision user + `COGNITO_*` on API |
| Gradle / SDK errors | Install SDK Platform matching `compileSdk` in `android/app/build.gradle` |
| `newArchEnabled` / CMake failures | Pin `newArchEnabled=false`; `npx expo prebuild --platform android --clean` |
| Gradle 9 / Foojay errors | Use Gradle **8.14.3** in `gradle-wrapper.properties` |
| Long path on Windows | Enable long paths or shorter repo path |

Release signing: EAS or `assembleRelease` — [production-release.md](production-release.md).
