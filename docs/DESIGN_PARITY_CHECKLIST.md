# Design parity checklist (Phase 10.5)

Compare **staging APK / web** against reference `demo_code/car-wash-user-mgmt-system/`.

| Route / screen | Demo reference | Staging build | Pass |
|----------------|----------------|---------------|------|
| Login / app gate | `LoginScreen.jsx` | `AppLockScreen.tsx` | ☐ |
| New entry | Entry flow | `index.tsx` entry tab | ☐ |
| Live queue | Queue cards | `index.tsx` queue tab | ☐ |
| Admin | Admin tab | `index.tsx` admin (role-gated) | ☐ |
| Installation | Glass black panel | `InstallationScreen.tsx` | ☐ |
| Supervisor onboarding | N/A in demo | `SupervisorNavigator.tsx` | ☐ |
| Six-segment schematic | N/A | `GarmentTopView.tsx` | ☐ |
| Segmented nav (3 tabs) | `.nav-bar` | Pill nav in mobile shell | ☐ |
| Primary `#FFD700` / bg `#000` | `index.css` | `@carwash/design-tokens` | ☐ |
| Footer “Powered by” | `App.jsx` | Supervisor + main footer | ☐ |
| Status bar light on dark | — | `expo-status-bar` in `AppShell` | ☐ |
| Splash black + gold | — | `app.json` splash | ☐ |

**QA:** attach screenshots to release zip per `docs/DELIVERABLES.md`.

**UX:** __________________ **QA:** __________________ **Date:** __________
