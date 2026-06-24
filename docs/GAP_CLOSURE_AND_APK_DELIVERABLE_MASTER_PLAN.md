# Master plan: Close all gaps + APK release deliverables

This document replaces ad-hoc gap notes with **one exhaustive, sequenced roadmap** spanning identity, tenancy, storage, persistence, supervisor UX, messaging, retention, multimodal AI, QA, DevOps, and **installable APK** artifacts.

**Scope boundaries**

- Implements the **seven product flows** defined in stakeholder review (Cognito/isolated storage, enrollment, biometric/PIN/app gate, supervisor pipeline, omnichannel notifications, post-treatment retention, six-segment capture + coverage + HF).
- Targets **existing monorepo** (`packages/api`, `packages/mobile` Expo RN, `packages/web`, `packages/ai-service`, `packages/shared`).
- **Out of scope** unless added later: iOS IPA for App Store, bespoke legal DPAs beyond standard retention hooks.

**Cross-cutting UX mandate**

All **production client surfaces** (`packages/mobile`, `packages/web`) SHALL match the **appearance, theme, typography, spacing, navigation layout, and component styling** embodied in **`demo_code/car-wash-user-mgmt-system/`** (reference Vite/React app)—specifically **black shell + gold (`#FFD700`) / amber-orangish (`#FDB931`) accents**, centered narrow column feel on web where applicable, segmented three-tab paradigm, glass cards, uppercase gold headings, footer “powered by” strip—unless an explicit stakeholder change order replaces that reference.

---

## Part A — Principles and non-negotiables

| # | Principle |
|---|-----------|
| A1 | **Authoritative tenancy** derives from authenticated identity (`customer_id` / `tenant_id` in token or resolved server-side)—never trusting client-selected tenant alone after bootstrap. |
| A2 | **Data isolation**: S3 and DB access constrained so a session cannot read/write another customer’s prefixes or rows—enforced via **IAM (STS federation or narrow role)** + **DB RLS/session variables** where applicable. |
| A3 | **Auditable transitions**: Enrollment, biometric enrollment, supervisor sign-offs, notification attempts, HF runs, retention deletes—all emit **immutable audit rows** (+ optional SNS/log export). |
| A4 | **Fail closed**: Missing claims, mismatched bucket, or failed biometric re-auth ⇒ block sensitive actions—not silent fallback. |
| A5 | **Visual fidelity**: Delivered screens undergo **comparison against demo reference** (`index.css`, `App.jsx`, `LoginScreen.jsx`, queue/entry layouts); blocking defects include wrong primary hues, inverted contrast (light theme), missing segmented nav analogue, non-conformant typography scale for headings/buttons—see **Part AX**. |

---

## Part AX — Visual design system (canonical: `demo_code/`)

**Source of truth (read-only for designers):**

| Asset | Role |
|-------|------|
| `demo_code/car-wash-user-mgmt-system/src/index.css` | **CSS variables** + component styles (panels, inputs, `.nav-bar`, `.btn-primary`, badges, modal) |
| `demo_code/car-wash-user-mgmt-system/src/App.jsx` | **App shell**: header logo area, segmented **three-route** navigation, footer, swipe between routes pattern |
| `demo_code/car-wash-user-mgmt-system/src/components/LoginScreen.jsx` | **License Gate / PIN-first** fullscreen layout pattern |
| Queue / Entry / Admin components | Card density, action button hierarchy |

**Recommended token extraction (implement as code, not duplication by eyeball)**

Publish a **`packages/design-tokens`** artifact (JSON + generated TS) or **`theme.tokens.ts`** with at minimum:

| Token | Value | Demo meaning |
|-------|-------|---------------|
| `color.background` | `#000000` | Page shell (`--bg-color`) |
| `color.surface.card` | `#121212` | Glass panel base (`--card-bg`) |
| `color.surface.elevated` | `#1E1E1E` | Inputs, queue rows |
| `color.primary` | `#FFD700` | Gold accent / primary CTA / active tab / H1-H3 headings |
| `color.primaryHover` | `#FDB931` | Hover / pressed affordance (**orangish yellow**) |
| `color.onPrimary` | `#000000` | Button label on gold |
| `color.text.primary` | `#FFFFFF` | Body (`--text-main`) |
| `color.text.muted` | `#9CA3AF` | Labels (`--text-muted`) |
| `color.border.default` | `#333333` | Stroke (`--border-color`) |
| `color.success` / `color.danger` | `#10b981` / `#ef4444` | Status semantics |
| `effect.bodyGradient` | `radial gradient` top `rgba(255,215,0,0.15)`→transparent | Subtle halo (see `:root body` rule) |

**Radii:** card **16–20px**; buttons/inputs **12px**—match demo.

**Typography:** **Outfit** first, **Inter** fallback (`expo-google-fonts/outfit`, web Google Fonts CDN or self-hosted). Maintain **uppercase + letter‑spaced** titles and **bold full-width CTAs**.

**Structural layout patterns to replicate**

| Pattern | Requirement |
|---------|----------------|
| **Nav** | Demo uses **pill bar** `.nav-bar` with **exactly three** primary sections (**New Entry** | **Live Queue** | **Admin**)—map supervisor journey tabs to **this visual control** even if RN uses bottom-tabs with same colors/proportions. |
| **Content width** | Web `#root` **max-width ~800px** centred; RN uses **consistent horizontal gutters** (~16dp) implying same readability. |
| **Login gate** | Pre-app **fullscreen black**, vertical balance, centred **glass** card, oversized PIN field centred, **gold CTA**, footer “Powered by” style strip (adapt logo assets per deployment). |
| **Lists** | Queue cards: dark elevated surface, hover/focus yellow border analogue (accessibility-safe focus rings). |
| **Modals** | Dark `#1E1E1E` surface **with gold outline** blur backdrop per `.modal-overlay` / `.modal-content`. |

**Brand assets**: Demo bundles **Khalid & Co** / **SnapView** raster logos—these are examples only. **Commercial builds** MUST swap in **tenant-provided PNG/SVG assets** wired via config—but **sizes, shadows (`drop-shadow` gold glow)** and placements mirror demo.

---

## Part B — Workstream map (dependency graph)

```
B0 Foundations (repos, branching, CI, secrets baseline + design-token package from demo_code palette)
    ↓
B1 Identity — Cognito, RBAC bridge, kiosk/PIN parity
    ↓
B2 Tenancy storage — Customer-scoped bucket/prefix resolver + STS or strict IAM profiles
    ↓
B3 Persistence — RDS (or Aurora) + migrations replacing InMemoryDb
    ↓
B4 API hardening — Controllers wired to repos, JWT/Cognito validators, webhook security
    ↓
B5 AI pipeline — Real S3→HF ingestion, scratches/treatments, segment metadata
    ↓
B6 Mobile + Web UI — Enrollment, biometric shell, supervisor flows, six-segment UX, **screens match `demo_code` theme/layout**, APK pipeline
    ↓
B7 Notifications — WhatsApp/SMS vendors, supervisor failover queue
    ↓
B8 Retention engine — Clock from treatment completion, lifecycle rules, audits
    ↓
B9 Non-functional — Load, pen-test prep, SOC2-friendly logging
    ↓
B10 Release — Staging/UAT → signed APK (+ optional AAB) + handover pack
```

Workstreams **B5** and **B6** can partially parallel once **B3** exposes stable APIs mockable from mobile.

---

## Part C — Phased backlog (exhaustive)

### Phase 0 — Program setup (calendar week ~1)

| ID | Deliverable | Acceptance criteria |
|----|-------------|---------------------|
| P0.1 | **Architecture decision record** (RDS vs Dynamo, Expo vs eventual Flutter parity) — **finalize** RDS PostgreSQL + keep Expo RN for APK unless mobile team reallocates | ADR merged in `docs/adr/` |
| P0.2 | **Environments**: `dev`, `staging`, `prod` AWS accounts or shared account with segregated KMS keys | Runbooks documented |
| P0.3 | CI: **GitHub Actions** (or your CI)—`typecheck`, `test`, `lint`, IaC validate on PR | Green main |
| P0.4 | Secrets: **Secrets Manager / SSM** parameters; zero secrets in APK except **public** pool id / API URL | Automated secret scan |
| P0.5 | **`packages/design-tokens`** (or `theme.tokens.ts`) extracted from **`demo_code/.../index.css`** palette + radii/type scale; **`packages/web`** & **`packages/mobile`** consume shared tokens (**no drifting hex literals** outside token file) | Design review PASS against Part AX table |

---

### Phase 1 — Cognito + RBAC (closes gap on flow #1 partially: identity)

| ID | Deliverable | Details | Acceptance criteria |
|----|-------------|---------|---------------------|
| P1.1 | **Cognito User Pool + App Clients** — mobile (`USER_PASSWORD_AUTH`/SRP/SRP+MFA-ready), optional web client | Hosted UI optional | Pool + clients in IaC |
| P1.2 | **Groups** map to canonical `Role`: `SUPER_ADMIN`…`SERVICE_AGENT`; **custom attrs** — `tenant_id`, `customer_id`, `organization_id`, `outlet_id` (mutable only by admin Lambda) | Pre-token generation / post-confirmation Lambdas sync from admin API | JWT contains claims verifiable without DB hit for coarse RBAC |
| P1.3 | **`authMiddleware` dual-mode** — Bearer from API-issued JWT (legacy kiosk) vs **Cognito RS256 JWKS validation** (`COGNITO_USER_POOL_ID`, `COGNITO_REGION`) | Gradual deprecation path | Automated tests both paths |
| P1.4 | **`UserProvisioner` Lambda or API job** — on first Cognito signup or admin invite, provision `users` row in RDS wired to Cognito sub | Match existing `Role` enums | Invite + login E2E on staging |

---

### Phase 2 — Per-customer S3 isolation (closes gap flow #1: bucket policy posture)

Pick **exactly one** isolation model:

| Model | When to use |
|-------|--------------|
| **2a · One bucket per customer** (`BucketName === customer_id` normalized) — SnapView SAM style | Few hundred customers max; IAM per bucket is manageable |
| **2b · Single org bucket + strict prefix `customer_id=…/` + STS session policy** | Many small customers |

| ID | Deliverable | Acceptance criteria |
|----|-------------|---------------------|
| P2.1 | IaC **`S3Buckets`** or prefixes + KMS keys customer-scoped model 2a/2b | Terraform/CDK snapshots reviewed |
| P2.2 | **`resolveStorageContext(auth)` service** picks bucket/key root from JWT `customer_id` | Wrong customer ⇒ 403 + audit |
| P2.3 | **`S3StorageProvider` refactor** accepts **runtime bucket/key prefix** resolved per-request (inject factory or async client cache)—not only static `AWS_S3_BUCKET` | Integration test cross-tenant forbidden |
| P2.4 | ECS task policy **narrow** OR **AssumeRoleWithWebIdentity** chain from Cognito Identity Pool tied to STS policy | AWS Security Hub / IAM Access Analyzer passes basic checks |

---

### Phase 3 — Operational SQL + optional Parquet/Athena (closes flow #1 data plane)

| ID | Deliverable | Acceptance criteria |
|----|-------------|---------------------|
| P3.1 | **PostgreSQL RDS** (+ Multi-AZ prod), **`schema`** from current entities (`User`, `Customer`, `Vehicle`, `WashRecord`, `ImageRecord`, `AuditLog`, `PricingRule`, new tables below) | Migrations tracked (Flyway/Prisma/Liquibase) |
| P3.2 | **`Repository`** implementations swapping `InMemoryDb` ⇒ SQL with **transactions** where needed | All existing REST tests green + new integration tests containers |
| P3.3 | **Reporting read models** initially SQL views; optionally **scheduled export** washes/images metadata to **`s3://…/analytics/parquet`** for Athena glue catalog | Athena query sanity on staging |

**New tables / columns (minimal)**

| Table / change | Purpose |
|----------------|---------|
| `device_enrollments` | customer_id, device_fingerprint_hash, biometric_enabled, enrolled_at |
| `vehicle_profiles` | First-class onboarding record per `(customer_id, plate_normalized)` linking to blob prefix |
| `vehicle_profile_media` | profile_id, segment_id, storage_key, capture_order, hf_job_id |
| `treatment_sessions` | supervisor_id, wash_id, customer_sign_off_storage_key (S3 pointer), recommendation_json_version |
| `notification_attempts` | wash_id, channel, provider_message_id, status |
| `retention_jobs` | resource_type, storage_key, delete_after_utc |

---

### Phase 4 — Installation & enrollment UX (closes flow #2)

| ID | Deliverable | Acceptance criteria |
|----|-------------|---------------------|
| P4.1 | **`InstallationScreen`** first launch: QR/manual **`customer_id`**, **`API_BASE_URL`** (TLS), optional Cognito—**fullscreen black**, **gold accent** inputs/buttons matching **demo `glass-panel`** / PIN gate hierarchy | **SecureStore** / Keystore persistence + **screenshot parity** vs `demo_code` entry flows |
| P4.2 | **Admin onboarding API**: `POST /api/v1/tenancy/bootstrap` guarded by onboarding token or IT admin ⇒ creates customer row + Cognito federation hook | QA script |
| P4.3 | **`ProfileBootstrapScreen`**: binds device to user profile after Cognito signup | Telemetry event `DEVICE_ENROLLED` |

---

### Phase 5 — App open: biometric + PIN (closes flow #3)

| ID | Deliverable | Acceptance criteria |
|----|-------------|---------------------|
| P5.1 | Integrate **`expo-local-authentication`** gates refresh-token vault unlock; **reuse demo LoginScreen proportions**—large centred PIN/keypad analogue, `'UNLOCK APP'` CTA semantics | Strong PIN fallback; **accent colors** match Part AX |
| P5.2 | **PIN** policy: PBKDF2 or Android Keystore-wrapped symmetric key derivation for local vault | Brute-force backoff |
| P5.3 | **Threat model note**: biometric gate is UX—**still** validates Cognito access token TTL / refresh offline policy | Refresh token expiry + rotation hooks |

---

### Phase 6 — Supervisor car onboarding pipeline (closes large part of flow #4)

| ID | Deliverable | Acceptance criteria |
|----|-------------|---------------------|
| P6.1 | **`SupervisorNavigator` screens** + **pill nav / header logo / footer rhythm** visually aligned with **`App.jsx`** + `index.css` (gold headings, segmented primary nav pattern) alongside state machine **`IDLE→PLATES→360_CAP→…`** | Visual diff checklist signed by PM + UX |
| P6.2 | **Plate front/back capture** — `/plates/recognize` enriched with **`view=front/back`**, real camera multipart upload not base64-demo | Confidence threshold → manual override |
| P6.3 | **`GET /customers/vehicles/by-plate`** returns profile + thumbnails index if enrolled; else **`POST /vehicle-profiles`** creates placeholder + prefixes | Idempotent normalized plate keys |
| P6.4 | **`POST /wash-sessions/bind-vehicle`** links active wash ↔ profile | Outlet isolation enforced |
| P6.5 | **`ScratchAssessmentService`** — dedicated HF Vision job (second model endpoint) + heuristic overlay flags | Response stored in RDS + parquet summary |
| P6.6 | **`TreatmentRecommendationEngine`** rules v1 (`rules YAML` compiled) + **`customer_sign_off`** captures signature bitmap → S3 PNG + hashed PDF audit | Lawyer stamp optional |

---

### Phase 7 — Notifications + supervisor failover (closes flow #5)

| ID | Deliverable | Acceptance criteria |
|----|-------------|---------------------|
| P7.1 | **`MessagingAdapter` impl** WhatsApp Cloud API OR Twilio; read `MESSAGING_API_KEY`/provider-specific secrets | Delivery webhook updates `notification_attempts` |
| P7.2 | Fallback: **`SUPERVISOR_CALLBACK_QUEUE`** in-app websocket or push (FCM) + **“call customer”** task | If phone invalid or provider dead |
| P7.3 | Extend wash status hooks: **automatic** triggers on **`Completed`** (configurable cooldown) | E2E with sandbox numbers |

---

### Phase 8 — Retention aligned to treatment end (closes flow #6 semantics)

| ID | Deliverable | Acceptance criteria |
|----|-------------|---------------------|
| P8.1 | Migrate retention clock: **`retentionDeletesAt = treatment_completed_at + 7d`** computed in job; onboarding images inherit when linked session completes — **overwrite** simplistic `createdAt + 7d` | Unit property tests across edge cases |
| P8.2 | **Unified policy DSL** if damage evidence must purge post-treatment (legal sign-off)—else keep exemption but document | Regulatory owner sign-off tracked in ADR |
| P8.3 | **EventBridge Scheduler** invokes retention Lambda nightly + on-demand reconcile | Deleted objects audit log |

---

### Phase 9 — Six-segment capture, coverage/overlap, HF LLM captions (closes flow #7)

| ID | Deliverable | Acceptance criteria |
|----|-------------|---------------------|
| P9.1 | **`GarmentTopView.tsx`** schematic with six **gold-outline** wedges on **black schematic** backdrop (modal gold border styling per demo); wedges use **elevated `#1E1E1E` fill** consistent with `.queue-item` | Accessible labels |
| P9.2 | **`SegmentCaptureStore`** maps `segment_id → latest ImageRecord`; blocks “complete” until all six present | Persistence offline queue |
| P9.3 | **`CoverageHeuristicService`** (v1): minimum resolution, laplacian blur score, pairwise **time-of-capture uniqueness** heuristic; optional ORB feature correspondence stub for overlap | Retry prompts surfaced to supervisor |
| P9.4 | **`HuggingFaceVlmAdapter`** refactor: downloads object from S3 (presigned streaming), multimodal **`…/pipeline` or Inference Endpoints**, prompt template **“Describe vehicle geometry + damage cues for segment {name}…”** JSON schema output | Stored in RDS + blobs in S3 `metadata/` |
| P9.5 | **`ai-service` productionization** — Redis/Bull prod always wired; HF rate limits/backoff DLQ aligned with retries | Grafana dashboard |

Remove legacy checks like **`drive.google.com`** branches in HF adapter.

---

### Phase 10 — Security, QA, observability

| ID | Deliverable | Acceptance criteria |
|----|-------------|---------------------|
| P10.1 | OWASP ASVS-aligned checklist for APIs + PIN/biometric | Internal review |
| P10.2 | **Synthetic E2E** (Detox or Maestro)** full supervisor happy path nightly **+ capture gold-theme regression screenshots** (Login, Entry, Queue) | Artefact screenshots stored in CI |
| P10.3 | **Structured logs** correlate `request_id`, `wash_id`, `customer_id`; PII hashing | Verified in staging |
| P10.4 | APK **ProGuard**/R8 + env separation (no staging keys in prod) | Build scan |
| P10.5 | **`DESIGN_PARITY_CHECKLIST.md`** — route-by-route sign-off (**Entry / Queue / Admin / Enrollment / segmented nav**) referencing **screenshots from demo build** versus staging APK/Web | QA + UX initials |

---

### Phase 11 — APK / deliverable packaging (closes “installable APK”)

| Track | Recommendation |
|-------|----------------|
| Primary | **`eas build`** (Expo Application Services)—**profile `production`** **Android APK** or **AAB** as required by Play—or **Gradle** `./gradlew assembleRelease` after `expo prebuild` |

| ID | Deliverable | Acceptance criteria |
|----|-------------|---------------------|
| P11.1 | **`eas.json`** profiles: `development`, `preview`, `production` pinning API URL placeholders via **eas env** injection | Builds reproducible locally |
| P11.2 | **Signing**: Android **upload keystore** in Secrets Manager CI; Gradle `RELEASE_STORE_*` wired | SHA256 fingerprint documented |
| P11.3 | **Artifacts** each release git tag:vX.Y.Z: `CarWash-{version}-{build}.apk` + **SBOM** (syft/grype optional) | Checksum `.sha256` |
| P11.4 | **`DELIVERABLES.md`** zipped pack: APK, RELEASE_NOTES (`CHANGELOG`), **staging API pointer**, **SmokeTestProcedure.pdf**, **PrivacyDataHandling.md**, **credential handoff cheat sheet IT-only** | Sign-off checklist table |
| P11.5 | Optional **`firebase app distribution`** or **Play Internal Testing** track invitations | Tester spreadsheet |
| P11.6 | **Splash + status bar**: Android **`StatusBar`** `light-content`; **splash / adaptive icon colors** derive from **black primary + gold accent** (`#FFD700`), not legacy blue/slate Expo defaults | Screenshot proof in DELIVERABLES zip |

---

## Part D — Effort sizing (ranges, coarse)

Assume **two senior full‑stack/mobile**, **one AWS engineer**, **one QA**, **fractional UX**. Calendar times are **ranges**.

| Phase | Duration (typical calendar) |
|-------|---------------------------|
| P0 Foundations | 0.5–1 wk (**+ token extraction & theme wiring across web/mobile**) |
| P1 Cognito + RBAC bridge | 1.5–2.5 wk |
| P2 Tenancy-aware S3 | 1–2 wk parallel after P1 start |
| P3 RDS repositories | 2–4 wk (largest)—split by domain bounded contexts |
| P4 Enrollment | ~1 wk |
| P5 Biometrics | ~1 wk |
| P6 Supervisor pipeline | 3–4 wk UX heavy |
| P7 Messaging | ~1–1.5 wk |
| P8 Retention | ~1 wk incl policy |
| P9 Segment + HF refactor | ~2–3 wk |
| P10 Security QA | Rolling + 1 focused wk buffer |
| P11 APK/CD | ~0.5–1 wk after feature freeze |

**Total critical path (~senior-loaded):** roughly **13–21 calendar weeks**. Parallelization (+ extra devs) trims wall clock but merges DB refactor risk — stage **RDS cutover milestones** aggressively.

---

## Part E — Risk register (top risks)

| Risk | Mitigation |
|------|-----------|
| Big-bang RDS swap freezes features | Feature flags **read-old/write-new** transitional window behind repository interface |
| Per-customer S3 explosion (model 2a) | IaC quotas + alerting; revisit model 2b |
| HF latency/cost overrun | Inference Endpoints autoscaled + batch jobs scratches separate |
| Biometric inconsistencies across OEM Android forks | Fallback PIN universally reliable path |
| Play Protect unknown sources friction | Prefer **AAB internal testing** invite over raw APK—but customer asked APK → deliver APK **and** documented sideload caveat |
| **UI drift** vs **`demo_code` black/gold** after iterations | Freeze palette in **`design-tokens`**, optional visual regression (**Percy/Chromatic**/Maestro image diff); **`DESIGN_PARITY_CHECKLIST.md`** gate |

---

## Part F — Definition of DONE (overall program)

Complete when **every item P0–P11** acceptance criteria holds on **staging**, a **golden path UAT scenario** scripted passes, **Part AX design parity checklist** (`P10.5`) is signed off (web + APK key routes), APK signed artifact stored with checksum & release notes, **`StatusBar`/splash/accent colors** conform to **`demo_code`** black + gold (**P11.6**), and **migration plan** proves cutover rollback.

---

## Part G — Next immediate actions (engineering kickoff checklist)

1. Merge this plan as source + create **tracked epics per phase** in your issue tracker.
2. Book **RDS schema workshop** exporting current TypeScript interfaces → DDL first draft **same afternoon**.
3. Extract **`packages/design-tokens`** from **`demo_code/car-wash-user-mgmt-system/src/index.css`** in first sprint (**P0.5**) so mobile/web refactor share one palette.
4. Stand up **staging Cognito** + **staging bucket model** skeleton before complex mobile UI.
5. Schedule **weekly cutover checkpoints** focusing on shrinking `InMemoryDb` usages to zero grep hits.

---

## Appendix — Local Phase 1 verification + Android Studio

- **IAM / Cognito:** Terraform skeleton under [`infra/terraform/`](infra/terraform/README.md).
- **Run the native Android project with Android Studio (Expo → Gradle):** see [`installation/android-studio.md`](installation/android-studio.md) (**optional**).

---

*Document generated for Car Wash Platform — aligns prior gap closure list with deterministic delivery.*
