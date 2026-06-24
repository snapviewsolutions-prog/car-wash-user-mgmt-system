# Flutter migration plan — verifiable, runnable steps

Migrate from the TypeScript monorepo (Expo mobile + React web + Express API) to:

- **Flutter** mobile app (Dart only on the client)
- **Dart** REST API (`shelf`) + **PostgreSQL** + **MinIO** (S3-compatible) on a single dev stack
- **3 roles:** `OWNER`, `SUPERVISOR`, `TECHNICIAN`
- **Flat tenancy:** `enterpriseId` → centers → bays → jobs

Each step below has **Actions**, **Verify** (commands you run), and **Done when** (pass criteria). Run steps in order; do not skip verification.

**Convention:** commands assume repo root `d:\Github\carwashapp` and PowerShell. Adjust paths if yours differ.

---

## Dart stack — high-level architecture

Two Dart packages share no code but talk over HTTP (`:8080`). The Flutter client never touches Postgres or MinIO directly; the API owns persistence and blob storage.

### System context

```mermaid
flowchart TB
  subgraph client["apps/flutter_app"]
    UI["Presentation<br/>screens · widgets · GoRouter"]
    DI["Core DI<br/>Riverpod providers · SessionController"]
    DOM["Domain<br/>entities · role guards"]
    ADP["Data adapters<br/>interfaces + REST impls"]
    UI --> DI
    DI --> ADP
    ADP -.->|uses| DOM
    UI -.->|reads| DOM
  end

  subgraph api["apps/api_server"]
    SRV["bin/server.dart<br/>Shelf router"]
    RT["Routes<br/>auth · enterprise · centers · users · vehicles · jobs · analytics"]
    SVC["Services<br/>AuthService · JobService · …"]
    MW["Middleware<br/>JWT auth · role checks"]
    IMG["JobImageService"]
    SRV --> RT
    RT --> MW
    MW --> SVC
    RT --> IMG
    IMG --> SVC
  end

  subgraph infra["Infrastructure (Docker)"]
    PG[("PostgreSQL :5433")]
    MINIO[("MinIO :9000")]
  end

  SECURE[("Secure storage<br/>tokens · bootstrap")]

  ADP -->|"HTTPS JSON<br/>Bearer JWT"| SRV
  DI --> SECURE
  SVC --> PG
  IMG --> PG
  IMG --> MINIO
```

### Flutter app layers (`apps/flutter_app/lib`)

```mermaid
flowchart LR
  subgraph presentation
    main["main.dart"]
    router["AppRouter / goRouterProvider"]
    screens["Screens<br/>Bootstrap · Login · Jobs · Bays · Analytics · Settings"]
    main --> router
    router -->|"redirect by SessionStatus"| screens
  end

  subgraph core
    session["SessionController"]
    providers["providers.dart"]
    storage["SecureStorageService"]
    session --> storage
    providers --> session
  end

  subgraph domain
    entities["Bootstrap · User · Job · Vehicle · Analytics"]
  end

  subgraph data
  direction TB
    ifaces["AuthAdapter · DataStoreAdapter<br/>BlobStorageAdapter · AnalyticsAdapter<br/>ImageProcessingAdapter · NotificationAdapter"]
    dio["DioClient<br/>baseUrl + Bearer interceptor"]
    rest["Rest*Adapter implementations"]
    ifaces --> rest
    rest --> dio
  end

  screens -->|"ref.watch providers"| providers
  session -->|"login / bootstrap"| ifaces
  providers --> ifaces
  rest -.->|maps JSON to| entities
  screens -.->|displays| entities
```

### API server layers (`apps/api_server/lib`)

```mermaid
flowchart TB
  entry["bin/server.dart"]

  subgraph routes["HTTP routes (shelf_router)"]
    auth_r["/auth"]
    ent_r["/enterprise"]
    ctr_r["/centers"]
    usr_r["/users"]
    veh_r["/vehicles"]
    job_r["/jobs"]
    ana_r["/analytics"]
    health["/health"]
  end

  subgraph services
    auth_s["AuthService"]
    ent_s["EnterpriseService"]
    ctr_s["CenterService"]
    usr_s["UserService"]
    veh_s["VehicleService"]
    job_s["JobService"]
    ana_s["AnalyticsService"]
    img_s["JobImageService"]
  end

  subgraph adapters
    blob["BlobStorageAdapter<br/>MinioBlobStorage"]
    ai["ImageProcessingAdapter<br/>NoOp (dev)"]
  end

  db[("Database<br/>postgres Connection")]
  minio[("MinIO bucket")]

  entry --> routes
  auth_r --> auth_s
  ent_r --> ent_s
  ctr_r --> ctr_s
  usr_r --> usr_s
  veh_r --> veh_s
  job_r --> job_s
  job_r --> img_s
  ana_r --> ana_s

  auth_s --> db
  ent_s --> db
  ctr_s --> db
  usr_s --> db
  veh_s --> db
  job_s --> db
  ana_s --> db
  img_s --> db
  img_s --> blob
  img_s --> ai
  blob --> minio
```

### Typical request flows

**Bootstrap → login → job list**

```mermaid
sequenceDiagram
  actor User
  participant Screen as BootstrapScreen / LoginScreen
  participant Session as SessionController
  participant Store as SecureStorageService
  participant DS as RestDataStoreAdapter
  participant Auth as RestAuthAdapter
  participant Dio as DioClient
  participant API as shelf Router
  participant Svc as JobService
  participant DB as PostgreSQL

  User->>Screen: enter enterpriseId
  Screen->>Session: bootstrapEnterprise()
  Session->>DS: getBootstrap(enterpriseId)
  DS->>Dio: GET /enterprise/{id}/bootstrap
  Dio->>API: HTTP
  API->>DB: read centers, bays, branding
  API-->>Session: Bootstrap JSON
  Session->>Store: write enterpriseId + bootstrap

  User->>Screen: email + password
  Screen->>Session: login()
  Session->>Auth: login()
  Auth->>Dio: POST /auth/login
  Dio->>API: HTTP
  API->>DB: verify user, issue JWT
  API-->>Session: tokens + User
  Session->>Store: write tokens + user
  Session->>Dio: setAccessToken()

  User->>Screen: JobQueueScreen
  Screen->>DS: listJobs()
  DS->>Dio: GET /jobs (Bearer)
  Dio->>API: HTTP + authMiddleware
  API->>Svc: listJobs(authContext)
  Svc->>DB: SELECT jobs (enterprise scoped)
  API-->>Screen: Job[]
```

**Job image upload (server-side blob path)**

```mermaid
sequenceDiagram
  participant App as Flutter app
  participant Blob as RestBlobStorageAdapter
  participant API as Job routes
  participant Img as JobImageService
  participant Store as MinioBlobStorage
  participant AI as ImageProcessingAdapter
  participant DB as PostgreSQL

  App->>Blob: upload image bytes
  Blob->>API: POST /jobs/{id}/images
  API->>Img: uploadJobImage()
  Img->>DB: validate job + insert metadata
  Img->>Store: putObject(storageKey)
  Img->>AI: process (optional)
  API-->>App: image record + URL
```

### Tenancy & roles

```mermaid
flowchart TD
  E["enterpriseId"] --> C1["Center"]
  E --> C2["Center"]
  C1 --> B1["Bay"]
  C1 --> B2["Bay"]
  C1 --> J1["Job"]
  B1 --> J1
  J1 --> V["Vehicle"]
  J1 --> I["Job images → MinIO"]

  subgraph roles["User.role (RBAC)"]
    OWNER["OWNER — full access"]
    SUP["SUPERVISOR — bays + analytics"]
    TECH["TECHNICIAN — jobs only"]
  end

  OWNER --> C1
  SUP --> C1
  TECH --> J1
```

| Layer | Package path | Responsibility |
|-------|--------------|----------------|
| Presentation | `flutter_app/lib/presentation/` | UI, navigation, screen-level Riverpod providers |
| Core / DI | `flutter_app/lib/core/` | Theme, config, `SessionController`, adapter wiring |
| Domain | `flutter_app/lib/domain/entities/` | Pure models + role capability helpers |
| Data | `flutter_app/lib/data/adapters/` | Port interfaces; `rest/` talks to API |
| API entry | `api_server/bin/server.dart` | Compose services, mount routes, start Shelf |
| API modules | `api_server/lib/{auth,jobs,…}/` | Route handlers → services → SQL |
| Storage | `api_server/lib/storage/` | `BlobStorageAdapter` → MinIO in dev |

---

## How to use this document

1. Create a tracking branch: `git checkout -b migration/flutter-phase-0`
2. Complete one step, run its **Verify** block, tick **Done when**.
3. Commit at phase boundaries (optional): `git commit -m "migration: phase N complete"`
4. Legacy JS packages stay untouched until **Phase 10**; the new stack lives alongside them.

---

## Prerequisites (run once)

### P1 — Toolchain

| Tool | Min version | Install (Windows) |
|------|-------------|-------------------|
| Flutter | 3.24+ | https://docs.flutter.dev/get-started/install/windows |
| Dart | 3.5+ (bundled with Flutter) | `flutter doctor` |
| Docker Desktop | 4.x | https://docs.docker.com/desktop/install/windows-install/ |
| Git | 2.x | already present |
| Android Studio | latest stable | for emulator + SDK (see `docs/SIMULATE_ANDROID_STUDIO.md`) |

**Verify:**

```powershell
cd d:\Github\carwashapp
flutter --version
dart --version
docker --version
docker compose version
```

**Done when:** all four commands print versions without error; `flutter doctor` shows at least one Android toolchain (emulator or device).

```powershell
flutter doctor -v
```

---

### P2 — Ports (avoid clashes with legacy API)

| Service | Port |
|---------|------|
| New Dart API | `8080` |
| PostgreSQL | `5433` (not 5432 — avoids local Postgres) |
| MinIO API | `9000` |
| MinIO console | `9001` |
| Legacy Express API | `3000` (unchanged) |

**Verify:** nothing listening on 8080/5433/9000:

```powershell
netstat -ano | findstr ":8080 :5433 :9000"
```

**Done when:** no LISTENING lines (or you note conflicts and change ports in `docker-compose.dev.yml` consistently).

---

## Phase 0 — Baseline snapshot (½ day)

Record what works today so you can compare after migration.

### Step 0.1 — Legacy health check

**Actions:** start legacy API (in-memory mode is fine).

```powershell
cd d:\Github\carwashapp
npm install
npm run api:dev
```

In a second terminal:

```powershell
curl.exe -s http://localhost:3000/api/v1/health
```

**Done when:** JSON response with a healthy status (HTTP 200).

Stop the legacy server (Ctrl+C) before Phase 1.

---

### Step 0.2 — Create migration directories

**Actions:**

```powershell
cd d:\Github\carwashapp
mkdir apps -ErrorAction SilentlyContinue
mkdir apps\api_server -ErrorAction SilentlyContinue
mkdir apps\flutter_app -ErrorAction SilentlyContinue
mkdir infra\docker -ErrorAction SilentlyContinue
mkdir docs\migration\checklists -ErrorAction SilentlyContinue
```

**Verify:**

```powershell
Test-Path apps\api_server, apps\flutter_app, infra\docker
```

**Done when:** all return `True`.

---

## Phase 1 — Local data plane (1 day)

Postgres + object storage without AWS.

### Step 1.1 — Docker Compose for Postgres + MinIO

**Actions:** create `infra/docker/docker-compose.dev.yml`:

```yaml
services:
  postgres:
    image: postgres:16-alpine
    environment:
      POSTGRES_USER: carwash
      POSTGRES_PASSWORD: carwash_dev
      POSTGRES_DB: carwash
    ports:
      - "5433:5432"
    volumes:
      - carwash_pg:/var/lib/postgresql/data
      - ../../apps/api_server/migrations:/docker-entrypoint-initdb.d:ro
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U carwash -d carwash"]
      interval: 5s
      timeout: 3s
      retries: 10

  minio:
    image: minio/minio:latest
    command: server /data --console-address ":9001"
    environment:
      MINIO_ROOT_USER: minioadmin
      MINIO_ROOT_PASSWORD: minioadmin
    ports:
      - "9000:9000"
      - "9001:9001"
    volumes:
      - carwash_minio:/data

volumes:
  carwash_pg:
  carwash_minio:
```

**Verify:**

```powershell
cd d:\Github\carwashapp\infra\docker
docker compose -f docker-compose.dev.yml up -d
docker compose -f docker-compose.dev.yml ps
```

**Done when:** `postgres` and `minio` show `healthy` or `running`.

---

### Step 1.2 — MinIO bucket bootstrap

**Actions:**

```powershell
docker run --rm --network docker_default `
  -e MC_HOST_local=http://minioadmin:minioadmin@minio:9000 `
  minio/mc mb local/carwash-images --ignore-existing
```

If network name differs, run `docker network ls`, find the compose network (e.g. `docker_default` or `carwashapp_default`), and substitute.

**Verify:** open http://localhost:9001 (login `minioadmin` / `minioadmin`) — bucket `carwash-images` exists.

**Done when:** bucket visible in console.

---

## Phase 2 — Database schema (1 day)

### Step 2.1 — SQL migrations

**Actions:** create `apps/api_server/migrations/001_core.sql` with target entities:

- `enterprises`, `centers`, `bays`, `users`, `vehicles`, `jobs`, `job_images`, `notification_events`, `analytics_snapshots`
- Roles: `OWNER`, `SUPERVISOR`, `TECHNICIAN` (CHECK constraint)
- Every row scoped by `enterprise_id`

Use the schema from the target spec (abbreviated starter — expand in repo):

```sql
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE TABLE enterprises (
  enterprise_id   TEXT PRIMARY KEY,
  name            TEXT NOT NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE centers (
  center_id       TEXT PRIMARY KEY,
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  name            TEXT NOT NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE bays (
  bay_id          TEXT PRIMARY KEY,
  center_id       TEXT NOT NULL REFERENCES centers(center_id),
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  label           TEXT NOT NULL,
  is_active       BOOLEAN NOT NULL DEFAULT TRUE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE users (
  user_id         TEXT PRIMARY KEY,
  enterprise_id   TEXT NOT NULL REFERENCES enterprises(enterprise_id),
  email           TEXT NOT NULL,
  display_name    TEXT NOT NULL,
  password_hash   TEXT NOT NULL,
  role            TEXT NOT NULL CHECK (role IN ('OWNER','SUPERVISOR','TECHNICIAN')),
  center_id       TEXT REFERENCES centers(center_id),
  is_active       BOOLEAN NOT NULL DEFAULT TRUE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (enterprise_id, email)
);

-- vehicles, jobs, job_images, notification_events, analytics_snapshots:
-- follow same enterprise_id scoping pattern (see target spec).
```

**Verify** (recreate DB to apply init scripts):

```powershell
cd d:\Github\carwashapp\infra\docker
docker compose -f docker-compose.dev.yml down -v
docker compose -f docker-compose.dev.yml up -d
Start-Sleep -Seconds 8
docker exec -it docker-postgres-1 psql -U carwash -d carwash -c "\dt"
```

**Done when:** tables `enterprises`, `centers`, `bays`, `users`, … are listed.

---

### Step 2.2 — Seed script

**Actions:** create `apps/api_server/migrations/002_seed_demo.sql`:

- Enterprise `demo-enterprise`
- One center, two bays
- Users: `owner@demo.local`, `supervisor@demo.local`, `tech@demo.local` (bcrypt hash for password `Demo123!`)

**Verify:**

```powershell
docker exec -it docker-postgres-1 psql -U carwash -d carwash -c "SELECT email, role FROM users;"
```

**Done when:** three users with correct roles appear.

---

## Phase 3 — Dart API scaffold (2 days)

### Step 3.1 — Initialize Dart server

**Actions:**

```powershell
cd d:\Github\carwashapp\apps\api_server
dart create . --template=server-shelf
dart pub add shelf_router postgres bcrypt jose dotenv mime http
```

Create minimal `lib/main.dart` with `GET /health` returning `{"status":"ok"}`.

**Verify:**

```powershell
cd d:\Github\carwashapp\apps\api_server
dart run bin/server.dart
# second terminal:
curl.exe -s http://localhost:8080/health
```

**Done when:** `{"status":"ok"}` (or equivalent) on port 8080.

---

### Step 3.2 — Environment file

**Actions:** create `apps/api_server/.env`:

```env
DATABASE_URL=postgresql://carwash:carwash_dev@localhost:5433/carwash
JWT_SECRET=dev-secret-change-in-production
S3_ENDPOINT=http://localhost:9000
S3_ACCESS_KEY=minioadmin
S3_SECRET_KEY=minioadmin
S3_BUCKET=carwash-images
```

**Verify:** API logs DB connection success on startup (add a startup `SELECT 1`).

**Done when:** server starts without DB connection errors.

---

### Step 3.3 — OpenAPI contract (source of truth)

**Actions:** create `docs/migration/openapi.yaml` defining all target routes:

| Method | Path |
|--------|------|
| POST | `/auth/login` |
| GET | `/auth/me` |
| POST | `/auth/refresh` |
| GET | `/enterprise/{enterpriseId}/bootstrap` |
| CRUD | `/centers`, `/centers/{centerId}/bays` |
| CRUD | `/users`, `/users/me` |
| CRUD | `/vehicles` |
| CRUD | `/jobs`, `/jobs/{jobId}/images` |
| GET | `/analytics/summary`, `/analytics/bay-utilization`, `/analytics/user-performance` |

**Verify:** validate YAML (optional tool):

```powershell
npx --yes @redocly/cli lint docs/migration/openapi.yaml
```

**Done when:** lint passes with zero errors.

---

## Phase 4 — Auth + bootstrap endpoints (2 days)

Implement in order; each endpoint gets a **curl acceptance test**.

### Step 4.1 — `POST /auth/login`

**Actions:** bcrypt verify against `users`; return `{ accessToken, refreshToken, user }`.

**Verify:**

```powershell
curl.exe -s -X POST http://localhost:8080/auth/login `
  -H "Content-Type: application/json" `
  -d "{\"enterpriseId\":\"demo-enterprise\",\"email\":\"tech@demo.local\",\"password\":\"Demo123!\"}"
```

**Done when:** HTTP 200, JSON contains `accessToken` and `role":"TECHNICIAN"`.

---

### Step 4.2 — `GET /auth/me`

**Verify:**

```powershell
$token = "<paste accessToken>"
curl.exe -s http://localhost:8080/auth/me -H "Authorization: Bearer $token"
```

**Done when:** returns same user email/role; HTTP 401 without token.

---

### Step 4.3 — `POST /auth/refresh`

**Verify:** exchange `refreshToken` for new `accessToken`; old access token rejected after expiry (set short TTL in dev, e.g. 60s).

**Done when:** refresh succeeds; expired access returns 401.

---

### Step 4.4 — `GET /enterprise/{enterpriseId}/bootstrap`

**Actions:** return enterprise metadata, centers, bays, feature flags — no secrets.

**Verify:**

```powershell
curl.exe -s http://localhost:8080/enterprise/demo-enterprise/bootstrap
```

**Done when:** JSON includes `enterpriseId`, `centers[]`, each with `bays[]`.

---

### Step 4.5 — Role guard middleware

**Actions:** helper `requireRole(['OWNER','SUPERVISOR'])` on mutating center routes.

**Verify:**

```powershell
# TECHNICIAN token → POST /centers → 403
# OWNER token → POST /centers → 201
```

**Done when:** role matrix matches spec for all protected routes.

---

## Phase 5 — Core CRUD APIs (3 days)

Build and verify one resource at a time.

### Step 5.1 — Centers & bays

| Verify | Command |
|--------|---------|
| List centers | `curl -H "Authorization: Bearer $owner" http://localhost:8080/centers` |
| Create bay | `curl -X POST .../centers/{id}/bays -d '{"label":"Bay 1"}'` |

**Done when:** CRUD works; `enterprise_id` isolation — login as different enterprise returns empty/forbidden.

---

### Step 5.2 — Users

**Verify:** `GET /users/me` matches token; `GET /users` OWNER-only lists staff.

---

### Step 5.3 — Vehicles

**Verify:**

```powershell
curl.exe -s "http://localhost:8080/vehicles?registrationNumber=KA01AB1234" -H "Authorization: Bearer $token"
```

**Done when:** lookup by registration works; create vehicle returns id.

---

### Step 5.4 — Jobs

**Actions:** map wash lifecycle: `Pending` → `InProgress` → `Completed`; assign `bay_id`, `technician_id`.

**Verify:**

```powershell
# Create job
curl.exe -X POST http://localhost:8080/jobs -H "Authorization: Bearer $tech" -H "Content-Type: application/json" -d "{...}"
# Patch status
curl.exe -X PATCH http://localhost:8080/jobs/{jobId} -d "{\"status\":\"Completed\"}"
```

**Done when:** invalid transitions return 409; completed job has `completedAt`.

---

## Phase 6 — Blob storage + images (2 days)

### Step 6.1 — Server `BlobStorageAdapter` (Dart)

**Actions:** interface + `MinioBlobStorage` implementation (put/get/delete).

**Verify:** unit test uploads bytes, returns key, downloads same bytes.

```powershell
cd d:\Github\carwashapp\apps\api_server
dart test test/blob_storage_test.dart
```

**Done when:** test passes.

---

### Step 6.2 — `POST /jobs/{jobId}/images`

**Actions:** multipart or base64 upload → `job_images` row + object key.

**Verify:**

```powershell
curl.exe -X POST http://localhost:8080/jobs/{jobId}/images `
  -H "Authorization: Bearer $tech" `
  -H "Content-Type: application/json" `
  -d "{\"contentBase64\":\"iVBORw0KGgo=\",\"segment\":\"front\"}"
```

**Done when:** response includes `imageId`, `storageKey`; object visible in MinIO console.

---

### Step 6.3 — `ImageProcessingAdapter` no-op

**Actions:** `processImage()` returns `{ status: stored }` only.

**Verify:** integration test — upload does not call external URLs.

**Done when:** test passes; hook interface documented for future plate/scratch/fade.

---

## Phase 7 — Retention cron (1 day)

### Step 7.1 — Weekly purge job

**Actions:** Dart script `bin/retention_purge.dart`:

- Per vehicle per rolling 7-day window, sum `job_images` byte size
- If > 50 MB, delete oldest images (DB row + blob) until under limit

**Verify (Windows dev — run in PowerShell):**

```powershell
cd d:\Github\carwashapp\apps\api_server
dart run bin/seed_retention_test_data.dart
dart run bin/retention_purge.dart --dry-run
dart run bin/retention_purge.dart
```

The seed script inserts a vehicle with images older than 7 days (outside the window) and recent images over the 50 MB cap. Dry-run should list 2 purge candidates; live run should leave the old images untouched.

**Done when:** dry-run prints candidates; live run deletes and logs count.

---

### Step 7.2 — Schedule (production)

**Actions:** document a **Linux cron** entry for the production VM. Do **not** paste this into PowerShell — `0 3 * * 0` is cron syntax, not a shell command.

**Linux VM (cron):** add to the deploy user's crontab (`crontab -e`):

```cron
0 3 * * 0 cd /opt/carwash/apps/api_server && dart run bin/retention_purge.dart >> /var/log/carwash-retention.log 2>&1
```

Runs Sundays at 03:00 UTC (adjust path and timezone as needed).

**Windows dev:** no scheduler required — run the PowerShell commands from Step 7.1 manually when testing.

**Done when:** documented in `apps/api_server/README.md`; manual run still works in dev.

---

## Phase 8 — Analytics (2 days)

**Prerequisites:** Docker Postgres up, API server running on `8080`, analytics seed applied.

```powershell
cd d:\Github\carwashapp\infra\docker
docker compose -f docker-compose.dev.yml up -d

# Apply analytics demo jobs (safe to re-run; skips existing rows)
Get-Content d:\Github\carwashapp\apps\api_server\migrations\004_analytics_demo_jobs.sql |
  docker exec -i docker-postgres-1 psql -U carwash -d carwash

cd d:\Github\carwashapp\apps\api_server
dart run bin/server.dart
```

In a second terminal, run the **Verify** blocks below. Prefer `Invoke-RestMethod` in PowerShell.

**PowerShell + `curl.exe` JSON:** use a **single-quoted** `-d` argument with escaped inner double quotes — `-d '{\"enterpriseId\":\"...\"}'`. Double-quoted `-d "{\"...\"}"` is mangled by PowerShell and yields `Invalid JSON body`; unescaped single quotes `-d '{"..."}'` also fail.

### Step 8.0 — Unit tests

**Verify:**

```powershell
cd d:\Github\carwashapp\apps\api_server
dart test test/analytics_service_test.dart
```

**Done when:** all tests pass (period math, SQL parity, bay utilization, user performance, RBAC).

---

### Step 8.1 — Summary endpoint

**Actions:** `GET /analytics/summary?centerId=&period=day|week`

Returns: `jobsCount`, `revenue`, `periodStart`, `periodEnd`.

**Verify:**

```powershell
$owner = (Invoke-RestMethod -Uri http://localhost:8080/auth/login -Method Post `
  -ContentType "application/json" `
  -Body '{"enterpriseId":"demo-enterprise","email":"owner@demo.local","password":"Demo123!"}').accessToken

$summary = Invoke-RestMethod `
  -Uri "http://localhost:8080/analytics/summary?period=week&centerId=demo-center-1" `
  -Headers @{ Authorization = "Bearer $owner" }

$summary | ConvertTo-Json
```

`curl.exe` alternative (single-quoted `-d`, escaped inner `"`):

```powershell
$owner = (curl.exe -s -X POST http://localhost:8080/auth/login `
  -H "Content-Type: application/json" `
  -d '{\"enterpriseId\":\"demo-enterprise\",\"email\":\"owner@demo.local\",\"password\":\"Demo123!\"}' `
  | ConvertFrom-Json).accessToken

curl.exe -s "http://localhost:8080/analytics/summary?period=week&centerId=demo-center-1" `
  -H "Authorization: Bearer $owner"
```

Cross-check against SQL (substitute `periodStart` / `periodEnd` from the API response):

```powershell
docker exec docker-postgres-1 psql -U carwash -d carwash -c "
  SELECT COUNT(*)::int AS jobs_count, COALESCE(SUM(price), 0) AS revenue
  FROM jobs
  WHERE enterprise_id = 'demo-enterprise'
    AND center_id = 'demo-center-1'
    AND status = 'Completed'
    AND completed_at >= '2026-06-15T00:00:00Z'
    AND completed_at <  '2026-06-22T00:00:00Z';
"
```

**Done when:** HTTP 200; `jobsCount` and `revenue` match the SQL row; seed includes at least 2 completed jobs (`demo-analytics-job-1` + `demo-analytics-job-2`, ₹600 minimum from seed alone).

---

### Step 8.2 — Bay utilization

**Actions:** `GET /analytics/bay-utilization?centerId=&period=week`

Metric: `occupiedMinutes / availableMinutes` per bay.

**Verify:**

```powershell
$util = Invoke-RestMethod `
  -Uri "http://localhost:8080/analytics/bay-utilization?period=week&centerId=demo-center-1" `
  -Headers @{ Authorization = "Bearer $owner" }

$util.bays | Where-Object { $_.bayId -in @('demo-bay-1', 'demo-bay-2') } |
  Format-Table bayId, occupiedMinutes, availableMinutes, utilization
```

**Done when:** `demo-bay-1` and `demo-bay-2` show `occupiedMinutes > 0` and `utilization > 0` (completed jobs with `bay_id` and `started_at` / `completed_at` in the period).

---

### Step 8.3 — User performance

**Actions:** `GET /analytics/user-performance?centerId=&period=week`

Returns per user: `jobsCompleted`, `revenueHandled`.

**Verify:**

```powershell
$perf = Invoke-RestMethod `
  -Uri "http://localhost:8080/analytics/user-performance?period=week&centerId=demo-center-1" `
  -Headers @{ Authorization = "Bearer $owner" }

$perf.users | Where-Object { $_.userId -eq 'demo-user-tech' } | Format-List

# TECHNICIAN must be rejected (403)
$tech = (Invoke-RestMethod -Uri http://localhost:8080/auth/login -Method Post `
  -ContentType "application/json" `
  -Body '{"enterpriseId":"demo-enterprise","email":"tech@demo.local","password":"Demo123!"}').accessToken

try {
  Invoke-RestMethod `
    -Uri "http://localhost:8080/analytics/user-performance?period=week&centerId=demo-center-1" `
    -Headers @{ Authorization = "Bearer $tech" }
  Write-Host "FAIL: expected 403"
} catch {
  if ($_.Exception.Response.StatusCode.value__ -eq 403) {
    Write-Host "OK: TECHNICIAN denied"
  } else { throw }
}
```

**Done when:** `demo-user-tech` appears with `jobsCompleted >= 2` and matching `revenueHandled`; OWNER/SUPERVISOR calls succeed; TECHNICIAN gets HTTP 403 on all `/analytics/*` routes.

---

## Phase 9 — Flutter app (2–3 weeks)

**Status:** Implemented in `apps/flutter_app`. All steps below have corresponding code; center/bay **create/update UI** for OWNER is read-only listing in v1 (API CRUD exists from Phase 5).

**Prerequisites:** Docker Postgres + MinIO up, Dart API on `8080`, analytics seed applied (Phase 8).

```powershell
cd d:\Github\carwashapp\infra\docker
docker compose -f docker-compose.dev.yml up -d

Get-Content d:\Github\carwashapp\apps\api_server\migrations\004_analytics_demo_jobs.sql |
  docker exec -i docker-postgres-1 psql -U carwash -d carwash

cd d:\Github\carwashapp\apps\api_server
dart run bin/server.dart
```

In a second terminal, run the **Verify** blocks below. Android emulator uses `http://10.0.2.2:8080` (default in `lib/core/config/app_config.dart`).

### Step 9.0 — Automated unit tests (no device)

**Verify:**

```powershell
cd d:\Github\carwashapp\apps\flutter_app
flutter analyze
flutter test
```

Or run the combined script (Flutter tests + optional API contract if server is up):

```powershell
cd d:\Github\carwashapp
.\scripts\flutter-phase9-verify.ps1
```

**Done when:** `flutter analyze` reports no issues; all tests pass:

| Test file | Covers |
|-----------|--------|
| `test/adapters/rest_auth_adapter_test.dart` | Login, `/auth/me`, error handling (mocked Dio) |
| `test/adapters/rest_data_store_adapter_test.dart` | Bootstrap fetch, 404 handling (mocked Dio) |
| `test/adapters/rest_analytics_adapter_test.dart` | Summary + bay utilization parsing (mocked Dio) |
| `test/domain/user_role_test.dart` | OWNER / SUPERVISOR / TECHNICIAN RBAC flags |
| `test/widget_test.dart` | Bootstrap JSON parsing |

---

### Step 9.1 — Create Flutter project

**Actions:** (already done)

```powershell
cd d:\Github\carwashapp\apps
flutter create flutter_app --org com.carwash --platforms android
cd flutter_app
flutter pub add flutter_riverpod go_router dio flutter_secure_storage local_auth url_launcher intl image_picker
```

**Folder structure (implemented):**

```
lib/
  domain/entities/
  data/adapters/          # interfaces + rest/ implementations
  presentation/screens/
  presentation/routing/
  presentation/widgets/
  core/config/
  core/di/
  core/storage/
```

**Verify:**

```powershell
cd d:\Github\carwashapp\apps\flutter_app
flutter analyze
flutter test
flutter run -d android
```

**Done when:** app launches on emulator/device (bootstrap screen, not counter demo).

---

### Step 9.2 — Dart adapter interfaces

**Actions:** interfaces + REST implementations under `lib/data/adapters/`:

- `DataStoreAdapter`, `BlobStorageAdapter`, `ImageProcessingAdapter`
- `NotificationAdapter`, `AuthAdapter`, `AnalyticsAdapter`
- Defaults: `RestDataStoreAdapter`, `RestAuthAdapter`, `RestAnalyticsAdapter`, etc. under `lib/data/adapters/rest/`

**Verify (mocked, no network):**

```powershell
cd d:\Github\carwashapp\apps\flutter_app
flutter test test/adapters/
```

**Done when:** all adapter tests pass without network.

---

### Step 9.3 — Enterprise bootstrap screen

**Actions:** first launch → text field `enterpriseId` → `GET /enterprise/{id}/bootstrap` → persist to secure storage.

**Verify (API contract — same call the app makes):**

```powershell
$bootstrap = Invoke-RestMethod -Uri http://localhost:8080/enterprise/demo-enterprise/bootstrap
$bootstrap | ConvertTo-Json -Depth 5
$bootstrap.centers | ForEach-Object { "$($_.name): $($_.bays.Count) bays" }

# Invalid enterprise → 404
try {
  Invoke-RestMethod -Uri http://localhost:8080/enterprise/not-a-real-id/bootstrap
  Write-Host "FAIL: expected 404"
} catch {
  if ($_.Exception.Response.StatusCode.value__ -eq 404) {
    Write-Host "OK: invalid enterprise rejected"
  } else { throw }
}
```

**Verify (manual on device/emulator):**

1. Clear app data (Settings → Apps → Car Wash → Storage → Clear data)
2. Launch app → enter `demo-enterprise` → Continue
3. Bootstrap result screen lists centers and bays → Continue to Login

**Done when:** bootstrap response cached in secure storage; wrong id shows error on bootstrap screen.

---

### Step 9.4 — Auth + biometric gate

**Actions:**

1. Login screen → `AuthAdapter.login`
2. Store tokens in `flutter_secure_storage`
3. On cold start → `local_auth` biometric → unlock tokens

**Verify (API — login payload the app sends):**

```powershell
$tech = Invoke-RestMethod -Uri http://localhost:8080/auth/login -Method Post `
  -ContentType "application/json" `
  -Body '{"enterpriseId":"demo-enterprise","email":"tech@demo.local","password":"Demo123!"}'

$tech.accessToken.Substring(0, 20) + '...'
$tech.user.role   # TECHNICIAN
```

**Verify (manual on device/emulator):**

1. After bootstrap, login as `tech@demo.local` / `Demo123!`
2. Kill app (swipe away), reopen → biometric prompt → main Jobs screen
3. Tap Sign out → returns to login; tokens cleared

**Done when:** cold start without biometric success cannot reach main; logout clears tokens.

---

### Step 9.5 — Role-based navigation

| Role | Screens |
|------|---------|
| TECHNICIAN | job queue, create job, capture images, complete job |
| SUPERVISOR | + bay overview, assign jobs, analytics (no owner settings) |
| OWNER | + user management, all analytics, centers listing |

**Verify (automated RBAC flags):**

```powershell
cd d:\Github\carwashapp\apps\flutter_app
flutter test test/domain/user_role_test.dart
```

**Verify (manual — tab visibility):**

| User | Email | Expected bottom tabs |
|------|-------|----------------------|
| TECHNICIAN | `tech@demo.local` | Jobs only |
| SUPERVISOR | `supervisor@demo.local` | Jobs, Bays, Analytics |
| OWNER | `owner@demo.local` | Jobs, Bays, Analytics, Settings |

For each role, sign out and sign back in. Confirm TECHNICIAN cannot navigate to `/settings/users` (redirect to Jobs). Confirm SUPERVISOR sees Bays + Analytics but no Settings tab.

**Done when:** tab visibility matches table; TECHNICIAN cannot open settings routes.

---

### Step 9.6 — Job flow end-to-end

**Verify (API happy path — mirrors app create → complete):**

```powershell
$tech = (Invoke-RestMethod -Uri http://localhost:8080/auth/login -Method Post `
  -ContentType "application/json" `
  -Body '{"enterpriseId":"demo-enterprise","email":"tech@demo.local","password":"Demo123!"}').accessToken

$headers = @{ Authorization = "Bearer $tech"; "Content-Type" = "application/json" }

# Lookup or create vehicle (same as CreateJobScreen — safe to re-run)
$plate = 'PH9TEST01'
$existing = Invoke-RestMethod -Uri "http://localhost:8080/vehicles?registrationNumber=$plate" -Headers $headers
if ($existing.Count -gt 0) {
  $vehicle = $existing[0]
  Write-Host "Using existing vehicle $($vehicle.vehicleId) ($plate)"
} else {
  $vehicle = Invoke-RestMethod -Uri http://localhost:8080/vehicles -Method Post -Headers $headers `
    -Body "{`"registrationNumber`":`"$plate`",`"centerId`":`"demo-center-1`"}"
  Write-Host "Created vehicle $($vehicle.vehicleId) ($plate)"
}

$job = Invoke-RestMethod -Uri http://localhost:8080/jobs -Method Post -Headers $headers `
  -Body "{`"vehicleId`":`"$($vehicle.vehicleId)`",`"centerId`":`"demo-center-1`"}"

# Upload image (1x1 PNG)
Invoke-RestMethod -Uri "http://localhost:8080/jobs/$($job.jobId)/images" -Method Post -Headers $headers `
  -Body '{"contentBase64":"iVBORw0KGgo=","segment":"front"}'

# Start job (Pending → InProgress), then complete (InProgress → Completed)
Invoke-RestMethod -Uri "http://localhost:8080/jobs/$($job.jobId)" -Method Patch -Headers $headers `
  -Body '{"status":"InProgress"}'

Invoke-RestMethod -Uri "http://localhost:8080/jobs/$($job.jobId)" -Method Patch -Headers $headers `
  -Body '{"status":"Completed"}'

Write-Host "Job $($job.jobId) completed"
```

**Verify (manual on device/emulator):**

1. TECHNICIAN creates job for a new plate
2. Captures 2+ images (camera)
3. Start Job → Mark Completed
4. WhatsApp intent opens with plate + status (or app chooser)

**Done when:** job visible in API; images in MinIO; WhatsApp message prefilled on completion.

---

### Step 9.7 — Analytics screens

**Actions:** `AnalyticsAdapter` → summary, bay utilization, user performance (list UI in v1).

**Verify (API — same endpoints the app calls):**

```powershell
$owner = (Invoke-RestMethod -Uri http://localhost:8080/auth/login -Method Post `
  -ContentType "application/json" `
  -Body '{"enterpriseId":"demo-enterprise","email":"owner@demo.local","password":"Demo123!"}').accessToken

$summary = Invoke-RestMethod `
  -Uri "http://localhost:8080/analytics/summary?period=week&centerId=demo-center-1" `
  -Headers @{ Authorization = "Bearer $owner" }

$summary | Format-List jobsCount, revenue, period
# Expect jobsCount >= 2 from analytics seed
```

**Verify (manual on device/emulator):**

1. Login as `owner@demo.local`
2. Open Analytics tab → non-zero Completed jobs and Revenue
3. Pull to refresh → numbers reload from API

**Done when:** OWNER/SUPERVISOR see analytics; TECHNICIAN has no Analytics tab; pull-to-refresh updates numbers.

---

### Phase 9 — Full automated gate

Run before starting Phase 10:

```powershell
cd d:\Github\carwashapp
.\scripts\flutter-phase9-verify.ps1
```

Then complete the manual device checks in Steps 9.3–9.7 once per role.

**Done when:** script exits 0; manual happy path passes for TECHNICIAN job flow and OWNER analytics.

---

## Phase 10 — Integration test suite (2 days)

### Step 10.1 — API integration tests

**Actions:** `apps/api_server/test/integration/` — spin against Docker Postgres + MinIO.

```powershell
cd d:\Github\carwashapp\infra\docker
docker compose -f docker-compose.dev.yml up -d
cd ..\..\apps\api_server
dart test test/integration
```

**Done when:** all integration tests green.

---

### Step 10.2 — Flutter integration test

**Actions:** `integration_test/app_test.dart` — bootstrap → login (test bypass or mock) → create job.

```powershell
cd d:\Github\carwashapp\apps\flutter_app
flutter test integration_test/app_test.dart -d android
```

**Done when:** test passes on emulator.

---

### Step 10.3 — Smoke script (single command)

**Actions:** create `scripts/migration-smoke.ps1` that:

1. Starts docker compose
2. Runs `dart test` on api_server
3. Curls `/health`, `/auth/login`, `/analytics/summary`

**Verify:**

```powershell
cd d:\Github\carwashapp
.\scripts\migration-smoke.ps1
```

**Done when:** script exits 0.

---

## Phase 11 — Production-shaped deploy (2 days)

### Step 11.1 — Single VM compose

**Actions:** `infra/docker/docker-compose.prod.yml` — api_server + postgres + minio (+ optional Caddy TLS).

**Verify on a test VM or locally:**

```powershell
docker compose -f infra/docker/docker-compose.prod.yml up -d --build
curl.exe -s http://localhost:8080/health
```

**Done when:** stack survives restart (`docker compose restart`).

---

### Step 11.2 — Flutter release APK

**Actions:**

```powershell
cd d:\Github\carwashapp\apps\flutter_app
flutter build apk --release --dart-define=API_BASE_URL=https://your-api.example.com
```

**Verify:** install APK on device; bootstrap + login against prod URL.

**Done when:** release APK completes; app works on physical device.

---

## Phase 12 — Cutover & decommission JS (1 day)

Only after Phases 1–11 pass.

### Step 12.1 — Freeze legacy packages

**Actions:** add `README.md` in `packages/mobile`, `packages/web`, `packages/api`:

> Deprecated — replaced by `apps/flutter_app` and `apps/api_server`. Do not add features.

**Verify:** `npm run api:dev` still starts (for reference) but CI marks legacy as deprecated.

---

### Step 12.2 — Update root README

Point developers to:

```powershell
cd infra/docker && docker compose -f docker-compose.dev.yml up -d
cd ../../apps/api_server && dart run bin/server.dart
cd ../flutter_app && flutter run
```

**Done when:** new developer can run stack from README alone.

---

### Step 12.3 — Remove legacy (optional, later)

When confident:

- Archive or delete `packages/mobile`, `packages/web`
- Remove AWS discovery stack from active deploy
- Keep `docs/` history

**Done when:** repo builds with Dart/Flutter only.

---

## Verification matrix (quick reference)

| Phase | One-liner proof |
|-------|-----------------|
| 0 | `curl localhost:3000/api/v1/health` (legacy) |
| 1 | `docker compose ps` → postgres + minio up |
| 2 | `psql \dt` shows new tables |
| 3 | `curl localhost:8080/health` |
| 4 | login returns JWT |
| 5 | job CRUD works via curl |
| 6 | image in MinIO |
| 7 | retention script reduces size |
| 8 | analytics totals match SQL |
| 9 | `.\scripts\flutter-phase9-verify.ps1` + device happy path |
| 10 | `migration-smoke.ps1` exits 0 |
| 11 | prod compose + APK |
| 12 | docs point to new stack |

---

## Role × capability checklist

Use `docs/migration/checklists/rbac-matrix.md` (create as you go). Minimum checks:

| Action | OWNER | SUPERVISOR | TECHNICIAN |
|--------|:-----:|:----------:|:----------:|
| Bootstrap enterprise | ✓ | ✓ | ✓ |
| Create center/bay | ✓ | ✗ | ✗ |
| Create job | ✓ | ✓ | ✓ |
| Complete job | ✓ | ✓ | ✓ |
| Upload images | ✓ | ✓ | ✓ |
| View analytics summary | ✓ | ✓ | ✗ |
| Manage users | ✓ | ✗ | ✗ |

**Verify each cell** with curl or Flutter manual test before Phase 12.

---

## Mapping from legacy concepts

| Legacy (TypeScript) | New (Dart) |
|---------------------|------------|
| `tenantId` | `enterpriseId` |
| `outletId` | `centerId` |
| — | `bayId` (new) |
| `WashRecord` | `Job` |
| `ImageRecord` | `JobImage` |
| `SERVICE_AGENT` | `TECHNICIAN` |
| `OUTLET_MANAGER` / `ORG_ADMIN` | `OWNER` |
| `SUPERVISOR` | `SUPERVISOR` |
| `/api/v1/washes` | `/jobs` |
| `/api/v1/tenancy/bootstrap` | `/enterprise/{id}/bootstrap` |
| Cognito | Email/password JWT (Postgres) |
| S3 | MinIO / any S3-compatible |

---

## Estimated timeline

| Phase | Duration |
|-------|----------|
| 0–1 | 1–2 days |
| 2–4 | 5 days |
| 5–8 | 8 days |
| 9 | 10–15 days |
| 10–11 | 4 days |
| 12 | 1 day |
| **Total** | **~5–6 weeks** (one developer, part-time adjust ×2) |

---

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| Postgres init scripts didn’t run | `docker compose down -v` and up again (wipes dev data) |
| Flutter can’t reach API on Android emulator | use `http://10.0.2.2:8080` not `localhost` |
| MinIO upload 403 | check bucket policy / credentials in `.env` |
| JWT 401 after refresh | verify `JWT_SECRET` stable across restarts |
| Port 8080 in use | change in `bin/server.dart` and Flutter `API_BASE_URL` |

---

## Next action (start here)

```powershell
cd d:\Github\carwashapp
git checkout -b migration/flutter-phase-0
flutter doctor
cd infra\docker
# create docker-compose.dev.yml per Step 1.1, then:
docker compose -f docker-compose.dev.yml up -d
```

When Phase 1 **Done when** passes, proceed to Phase 2.
