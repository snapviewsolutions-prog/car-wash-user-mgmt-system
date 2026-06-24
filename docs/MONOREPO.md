# Monorepo developer guide

npm workspaces monorepo rooted at `packages/*`. Install and run commands from the **repository root** unless noted.

## Prerequisites

- Node.js **>= 20**
- npm **>= 10**

## First-time machine setup

From the repo root:

```bash
npm run setup
```

On Windows you can also run:

```powershell
.\scripts\setup.ps1
```

This checks Node/npm, runs `npm install`, builds shared libraries, and runs an **interactive environment wizard** (API messaging, secrets) that writes `packages/api/.env`, `packages/mobile/.env`, and `packages/web/.env`.

Full install docs (required vs optional): [`docs/installation/README.md`](installation/README.md).

Re-run only the wizard (no reinstall):

```bash
npm run configure
```

Skip the wizard during setup: `CARWASH_SKIP_CONFIGURE=1 npm run setup`

## Daily commands

| Goal | Command |
|------|---------|
| Install all dependencies | `npm install` |
| Web admin (Vite) | `npm run web:dev` |
| Mobile (Expo) | `npm run mobile:dev` |
| REST API | `npm run api:dev` |
| Configure `.env` (messaging, secrets) | `npm run configure` |
| Build all packages | `npm run build` |
| Typecheck all packages | `npm run typecheck` |
| Run all tests | `npm run test` |

## Adding dependencies

**Web, API, AI, shared, design-tokens:**

```bash
npm install <package-name> -w @carwash/web
npm install <package-name> -w @carwash/api
```

**Mobile (Expo — use SDK-compatible versions):**

```bash
npm exec -w @carwash/mobile -- npx expo install <package-name>
```

Do not use `expo install --workspace=…`; the Expo CLI does not expose that flag. Use `npm exec -w @carwash/mobile` instead.

## Workspace packages

| Name | Path |
|------|------|
| `@carwash/web` | `packages/web` |
| `@carwash/mobile` | `packages/mobile` |
| `@carwash/api` | `packages/api` |
| `@carwash/ai-service` | `packages/ai-service` |
| `@carwash/shared` | `packages/shared` |
| `@carwash/design-tokens` | `packages/design-tokens` |

## React versions

Root `package.json` pins `react` and `react-native` via `overrides`. Root `.npmrc` sets `legacy-peer-deps=true` so npm does not fail on peer mismatches from packages not yet updated for React 19.

## Environment files

| Package | Template | Used by |
|---------|----------|---------|
| `packages/api` | `.env.example` → `.env` | `npm run api:dev` |
| `packages/mobile` | `.env.example` → `.env` | `npm run mobile:dev` |

See `docs/runbooks/ENVIRONMENTS_AND_SECRETS.md` for production secrets guidance.
