# Android Studio (optional)

**Optional** — open the Flutter Android project in Android Studio for emulator debugging or Gradle tasks.

Primary workflow: **[mobile-android.md](mobile-android.md)** and **[apk-generation.md](apk-generation.md)**.

---

## Prerequisites

| Item | Required? |
|------|-----------|
| Android Studio (stable) + SDK + virtual device | **Required** for this path |
| Flutter SDK (`flutter doctor`) | **Required** |
| Dart API on host | **Required** — emulator uses `http://10.0.2.2:8080` |

---

## Open project

1. Android Studio → **Open** → `apps/flutter_app/android`
2. Gradle sync → select device → **Run** (or use `flutter run` from `apps/flutter_app`)

Start the API in another terminal:

```powershell
cd apps\api_server
dart run bin/server.dart
```

---

## Troubleshooting

| Symptom | Remedy |
|---------|--------|
| `JAVA_HOME is not set` | Set `JAVA_HOME` to Android Studio JBR |
| App cannot reach API | Emulator: `http://10.0.2.2:8080`; USB device: host LAN IP |
| Gradle / SDK errors | Run `flutter doctor --android-licenses` |
| Long path on Windows | Enable long paths or use a shorter repo path |

Release APK: `.\scripts\flutter-build-release-apk.ps1` — see [apk-generation.md](apk-generation.md).
