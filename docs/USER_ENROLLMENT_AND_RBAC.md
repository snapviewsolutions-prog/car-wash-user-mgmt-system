# User enrollment and role governance (Snapview × client orgs × outlets)

This document describes **who can do what**, how **central permission governance** fits your requirement (“not configured per individual app”), and **practical enrollment steps**. It aligns with your product direction and with the codebase’s notion of tenants, organizations, outlets, and `Role` in `@carwash/shared`.

**Important:** Permissions that control access to APIs and data must be **enforceable server-side**. Any Google Drive artifact is useful for **workflow, audit, or human-readable policy**, but it must not be the only enforcement layer unless you deliberately accept higher risk (see §4).

---

## 1. Confirmed policy decisions (2026 stake‑in)

These are **locked for initial implementation** unless product explicitly revises them.

| # | Topic | Decision |
|---|--------|----------|
| 1 | `SUPER_ADMIN` in production | **Break-glass access** only, with **full audit trail** (and client-visible policy where contractually required). |
| 2 | `ORG_ADMIN` | **Exactly one** `ORG_ADMIN` per organization **for now** (no deputy org admin until you expand the model). |
| 3 | `SUPERVISOR` ↔ outlet | **One supervisor account → one `outletId` only** (no cross-outlet supervisor without a future role/membership redesign). |
| 4 | Tariff / pricing vs revenue | **`SUPERVISOR` may see tariff and treatment pricing for their own outlet** (operational quoting). **`SUPERVISOR` must not** see **revenue / financial reporting** (settlements, P&L-style views, payment rails, aggregates used for finance)—enforce per API capability. |
| 5 | Device access / kiosk | **Staff-only authenticated sessions** (per-user identity) for liability; **do not** use shared PIN-as-user for production. Deprecate or restrict kiosk PIN paths accordingly. |
| 6 | `REGIONAL_MANAGER` | **Enrollment blocked**; **effective permissions `[]`** (same treatment as `SERVICE_AGENT` / `READ_ONLY_AUDITOR` until activated). |
| 7 | Vehicle imagery telemetry | Photos **stay on handset** (~**7 day** local recycle); cloud stores **identifiers + concise descriptors + device binding + audits** (**§§6.5–8**); optional deferred share to registered owner (**consent persisted**). |

---

## 2. Role definitions (policy intent)

The following reflects **your stated intent**. Implementation should map these to a **central** role–permission matrix and enforce checks in the API (not only in mobile/web shells).

### 2.1 `SUPER_ADMIN` (installer / Snapview)

- **Scope:** Intended for **Snapview staff** (“installer firm”).
- **Stability:** Same **logical role** everywhere; identities can be Snapview-managed (not reused as client outlet staff accounts).
- **Typical responsibilities:** Bootstrap new deployment, create/link **organizations** and **initial outlets**, hand off privileged access to **`ORG_ADMIN`**, troubleshoot platform-wide configuration.
- **Data access:** By default should be able to operate across **all tenants/clients** only where product policy allows (prefer **break-glass** + audit for production data).

### 2.2 `ORG_ADMIN` (client IT / owner)

- **Scope:** Entire **`organizationId`** across **all outlets** for that organization.
- **User lifecycle:** May **invite, activate, deactivate, reassign roles** within the organization (excluding `SUPER_ADMIN` unless explicitly designed).
- **May also act as** installation/sign-off owner beside Snapview during first deployment.
- **Cardinality:** **One** `ORG_ADMIN` per org in the initial phase (see §1); **do not expose “add another ORG_ADMIN”** in-product until delegation is formally supported.
- **Data access:** All outlets **for that organization** (subject to eventual feature flags).

### 2.3 `OUTLET_MANAGER`

- **Outlet scope:** **Single outlet** (`outletId`): queue, ops, staffing views for that outlet, **and revenue for that outlet** per §1 (financial/reporting surfaces for that outlet).
- **User admin:** **No** capability to provision or revoke users/system roles; must route requests to **`ORG_ADMIN`** (tracked as a workflow/ticket).

### 2.4 `SUPERVISOR`

- **Outlet binding:** **Exactly one** `outletId` per supervisor (see §1).
- **Operational flow:** Vehicle intake/onboarding; recommend treatments; capture **before/after** interior/exterior imagery **stored on supervisor device (~7‑day recycle; not uploaded as blobs)**; submit **concise textual descriptors**, **capture timestamps**, and **device-binding identifiers** plus **customer sign-off** metadata to backend; reinspect outcome; explain results to customer; close work order (**§6.5**).
- **Tariff / pricing:** May read **outlet-scoped** treatment catalog and tariff data needed to **operate** the lane (quotes, packages, upsells).
- **Revenue / finance:** **Must not** see **revenue and financial-reporting** capabilities (payments, settlements, org P&L-style dashboards, finance exports)—enforce at API layer for every such route.

### 2.5 Placeholder roles (**no enrollment** yet)

Until you explicitly activate them:

| Role (`@carwash/shared`) | Enrollment | Effective permissions |
|--------------------------|------------|-----------------------|
| `SERVICE_AGENT` | **Blocked / no enrollment** | **None** |
| `READ_ONLY_AUDITOR` | **Blocked / no enrollment** | **None** |
| `REGIONAL_MANAGER` | **Blocked / no enrollment** | **None** |

**Implementation note:** Even if a JWT contains such a role, the server must treat capability lists as **`[]`** for these roles until a future policy version expands them.

---

## 3. “Central permission list” (what should own the truth)

Your requirement means: **applications (web kiosk, Expo staff app, etc.) read capabilities from a governed source**, not silo config per binary.

Recommended pattern:

1. **Canonical store** — e.g. **Firestore collections** (`policy_versions`, `role_permissions`) or Postgres tables if you consolidate on SQL.
2. **Server enforcement** — every API route declares required permission(s); authorization middleware resolves **effective permissions** from `(role + policy_version + optional overrides)`.
3. **JWT stays lean** — token carries **`userId`**, **`organizationId`**, **`outletId`**, **`role`**, **`policyVersion`** (or fetch policy after verify). Do **not** embed the full permission array in JWT long-term unless you accept stale-token risk unless paired with short TTL + refresh.
4. **Client UX** — mobile/web hides buttons using the same capability list **for usability only**; trust boundary is server checks.

First-time deployment can seed:

- Outlet records and default policy version.
- `SUPER_ADMIN` bootstrap credential (prefer **Google OIDC restricted to `@snapview...`**) or keyed invite link rotated after use.
- First `ORG_ADMIN` invite.

Adding a **new outlet** remains an **`ORG_ADMIN` or SUPER_ADMIN operational task** updating org/outlet graph; policy can stay unchanged unless outlet-specific exemptions are introduced later.

---

## 4. Google Workspace / Gmail / Google Drive: how to use it well

Drive is optimized for documents and collaboration, **not atomic authorization**. Using a shared spreadsheet or JSON “policy file” **on Drive** as the runtime master for permissions implies:

- Users with edit access can accidentally or maliciously elevate privileges unless you solve signing, versioning, and provenance separately.
- There is **no transactional commit** tying role changes to your user database consistently without a mediator.

### 4.1 Recommended use of Drive (paired with centralized backend)

Use Drive for:

- Enrollment **runbooks**, sign-off templates, checklists (“this outlet went live”).
- **Exports** of the active permission matrix (PDF/CSV) for auditors.
- Supporting evidence for supervisor customer sign-offs (with retention policy aligned to GDPR/local law—not “forever default” unless justified).

Treat **Firestore + Admin API / Cloud Functions** as the authoritative policy store synced **from approved changes** via an internal admin portal or scripted pipeline—not from arbitrary Drive edits.

### 4.2 If you insist on Sheets/Drive-backed policy input

Treat Sheets as **staging**, not runtime:

| Step | Control |
|------|---------|
| 1 | Locked-down Sheet; Apps Script **only** runnable by Workspace admins |
| 2 | Script submits changes to **`/admin/policy-proposals`** with **HMAC/service account JWT** |
| 3 | Server validates schema, semver bump, reviewer approval (two-person rule for SUPER_ADMIN/OR G_ADMIN tier) |
| 4 | Server writes **`policy_versions`** atomically |

**Alternate path:** No Sheets—use **`firebase remote config`** feature flags **only for coarse toggles**. Fine-grained RBAC still belongs in Firestore/policy documents you version.

---

## 5. Alternate central identity / governance paths

| Approach | What you centralize | Pros | Cons / risks |
|---------|---------------------|------|--------------|
| **A. Firebase Auth + Firestore policy (GCP-native)** | Users in Auth; RBAC/policy in Firestore; Google Sign-In + Workspace domain hints | Fits existing Node stack deps; realtime policy fetch; granular security rules alongside API checks | Requires disciplined server validation; Blaze billing at scale |
| **B. Google Workspace + OIDC (“Sign in with Google”) + IAM** | Human identities in Workspace groups; optionally sync group→role nightly | Businesses already pay for Gmail/Drive/groups | Group sync complexity; still need app-side permission enforcement |
| **C. Dedicated IdP — Microsoft Entra ID / Okta** | SSO, MFA, lifecycle, privileged access workflows | Strong enterprise contracts, HR-driven joiner/mover/leaver | Per-seat cost; integration build |
| **D. Hosted auth vendor — Clerk / Auth0** | Faster UI for invitations, MFA | Low build time initially | Monthly MAU/hosted user fees accumulate |
| **E. Self-hosted Keycloak / Zitadel** | Full OSS control | Predictable infra cost | Ops burden patches, HA, backups |

Pick **one source of identity truth** plus **your own policy plane** (`A` is the default fit for this repo’s direction unless you already standardized on Entra/Okta corporately).

---

## 6. Indicative cost snapshot (orienting only — verify current pricing before budgeting)

Costs depend on geography, negotiated enterprise agreements, MAU counts, retention, imaging storage, regions, compliance add-ons.

| Bucket | Typical range / model | Notes & rationale |
|--------|------------------------|-------------------|
| **Google Workspace (Business tiers)** | On the order of **per user / month per mailbox** (tiered by region) | You pay primarily for Gmail, Drive storage, Meet, Groups—not for SaaS-grade authorization storage. Keeps collaborator identity consistent with Google OAuth. |
| **Firebase Authentication** | Generally **included** in Spark for moderate usage with paid features on Blaze beyond free thresholds | Fits Google Sign-In; scales with Monthly Active Users. |
| **Cloud Firestore** | Priced **per document read/write/delete** plus storage | Permissions fetched per session or cached with TTL—you must optimize reads to control spend. Large photo metadata traffic dominates car-wash workloads more than RBAC docs. |
| **Cloud Functions / Cloud Run jobs** | **Per invocation / vCPU‑sec** minima | Needed if you automate policy sync, onboarding webhooks. |
| **Identity provider alternative (Clerk/Auth0 class)** | **Per monthly active SSO user** tiers | Faster product velocity short term; revisit when MAU crosses mid-tier breakpoints. |

**Cost reasoning:** Keeping RBAC authoritative data in Firestore/policy tables on your backend is cheap relative to imaging, PDF generation, outbound SMS, etc. Overspending tends to happen from **unchecked Firestore listeners**, **bloated aggregates**, **unbounded supervisor photo retention**, or **premium IdP SKUs sooner than operational need**.

### 6.1 Operational data: SQL vs columnar (**Parquet**)

| Layer | Fits well | Typical use in this platform |
|-------|-----------|------------------------------|
| **SQL (e.g. Cloud SQL PostgreSQL)** or **Firestore / document DB for operational workloads** | **Row-level updates**, FK-style integrity, transactional consis­tency per job, **`outlet_id` / `organization_id`** filters for RBAC, low-latency staff apps | Live queue state, wash job lifecycle, user directory links, tariff rows scoped by outlet |
| **Parquet (+ object storage, e.g. GCS) + warehouse (often BigQuery)** | **Cheap bulk scans**, append-heavy history, BI, regulatory export packs, offline ML | Archived job facts, flattened audit timelines, aggregates for **org/revenue dashboards** |
| **Parquet-only as system-of-record for live operations** | **Poor fit** — no ergonomic per-row concurrency, ACL per job, or low-latency partial updates comparable to OLTP engines | Avoid replacing PostgreSQL/Firestore for “who is on the conveyor right now,” sign-off mutations, RBAC lookups |

**Reasonable hybrid:** Operational truth in **SQL or Firestore**; **scheduled or streaming export** (Change Data Capture, batch ETL) to **Parquet in GCS** for BigQuery/long-term retention. Parquet excels at **analytics cost per TB scanned**, not staff-facing CRUD latency.

### 6.2 Scenario: 5 outlets, ~1 500 vehicles/outlet/month — indicative **Google-only** infra cost band

Rough order of magnitude for **GCP + Firebase (Blaze)**, excluding **Workspace** mailboxes ([Google Cloud Pricing Calculator](https://cloud.google.com/products/calculator)). **Throughput is “vehicles serviced per month”** (assume one dominant service record per vehicle visit unless you meter multiple jobs separately). **Total ~7 500 service records/month**.

| Driver | Conservative assumption | Why it dominates |
|--------|-------------------------|------------------|
| **Object storage + egress** | 6–15 photos/job, **~1 MB average** compressed → ~**45–115 GB**/month ingest; retained **90–365 days** | Usually the **first real bill line** for car-wash evidence |
| **Firestore** | Tens–low hundreds writes/job; bounded reads via **sessions + TTL cache**, no “whole collection” snapshots on every keystroke | Can stay modest if modeled carefully; spikes if every screen uses **persistent listeners over large slices** |
| **Auth / Cloud Run / Cloud Functions / Cloud SQL** | ~20–80 staff MAU combined; modest API RPM | Normally **much smaller than media** |
| **BigQuery / Parquet lake** | Optional; scans on curated Parquet/monthly loads | Charges when you frequently scan **cold history** — control with partitions and clustered tables |

**Illustrative monthly bands** (USD, omitting regional tax/discount — **must be re-run in the official calculator**):

| Band | GCP + Firebase (ops + retained media footprint) | Heuristic |
|------|---------------------------------------------------|-----------|
| **Lean** | **~$35–120** | Good compression, thumbnails + full-res archived to **nearline**/lifecycle rules after 30 days, restrained Firestore read patterns |
| **Typical** | **~$120–450** | More photos per visit, hotter Standard storage, richer indexing, staging + backups |
| **Heavy** | **~$450–1200+** | Frequent egress (reviewing originals), long hot retention everywhere, naive listeners, duplicated denormalizations |

Add **Workspace** separately: **mailbox count × Workspace Business tier price** from [Google Workspace pricing](https://workspace.google.com/pricing/) (not part of infra above). Multiply orgs once you SaaS-multi-tenant; this scenario is **one organization**.

**Rationale:** At **~7 500 visits/month**, Firestore/doc counts alone rarely exceed **SMB hundreds** unless the app wastes reads. **Evidence photos** dominate at **GB-scale growth**.

### 6.3 Scenario: same footprint on **AWS** — mapping and indicative cost band

**Equivalent building blocks** (architecture dependent; not a mandated stack):

| Concern | Google (reference §6.2) | Typical AWS analogue |
|---------|--------------------------|---------------------|
| Auth | Firebase Auth | **Amazon Cognito** (user pools); optional federation (Google Workspace IdP stays possible) |
| Document / low-latency ops store | Firestore | **DynamoDB** (or consolidate on **RDS PostgreSQL**) |
| Operational SQL | Cloud SQL PostgreSQL | **Amazon RDS PostgreSQL** (or **Aurora Serverless v2**) |
| Object evidence store | Cloud Storage | **Amazon S3** (+ **Intelligent-Tiering**, **lifecycle** to Glacier/IA classes) |
| Stateless API | Cloud Run / Cloud Functions | **AWS Lambda + API Gateway** or **ECS/Fargate** / **App Runner** |
| Analytics / Parquet | BigQuery (+ GCS) | **S3 Parquet + Amazon Athena**, or **Redshift Spectrum**, **AWS Glue catalog** |
| Push / realtime (if used later) | FCM etc. | **SNS**, **Pinpoint**, or third-party |
| Operational metrics | Cloud Monitoring | **CloudWatch**, **X-Ray**, **Contributor Insights** |

**Same throughput assumptions as §6.2** (~7 500 visits/month, photo-heavy). **Rough monthly bands for AWS infra only** (no Google Workspace analogue here—would be **IAM Identity Center**, **SES**, separate IdP tiers, etc.):
Use [AWS Pricing Calculator](https://calculator.aws/) for your Region.

| Band | AWS (all-in infra for this scenario, illustrative) | Heuristic |
|------|------------------------------------------------------|-----------|
| **Lean** | **~$40–140** | S3 lifecycle + tiers, RDS **small**/burstable + minimal backup, restrained Dynamo/Lambda/API if serverless-heavy, low egress |
| **Typical** | **~$130–500** | Multi-AZ small RDS footprint, fuller CloudWatch/logging, richer API concurrency, warmer Fargate or steady Lambda concurrency |
| **Heavy** | **~$480–1400+** | Always-on multi-AZ, large **egress from S3/CloudFront** (originals replayed constantly), naive Dynamo read patterns or OpenSearch addons |

**Cost vs GCP:** At this scale, **total cost typically lands within the same broad band**: object storage GB-months plus **RDS or equivalent** plus API/compute dominates both clouds. Winners/losers emerge from **egress assumptions**, whether you optimize **RDS reserved** instances or **Compute Savings Plans**, and whether analytics (Athena scanned TB) spikes.

**Organizationally:** Prefer AWS if procurement, compliance, residency, marketplace credits, or your team skill base already gravitates there. Prefer GCP if Firebase/Firestore product fit shortens iteration (your codebase already aligns with GCP-adjacent patterns). Hybrid (Cognito + RDS anywhere) is feasible but increases integration glue.

### 6.4 If blobs never hit cloud (**no Firebase/GCS photo objects**)

If you **omit cloud object storage** for vehicle pixels (no retained JPEG/HEIC in GCS), the bill profile changes sharply versus §6.2:

| What falls away | Typical cost effect |
|-----------------|---------------------|
| GCS **GB‑months**, **lifecycle**, **multipart**, **egress** replaying originals | Often **subtracts tens to hundreds USD/month** versus photo-heavy assumptions |
| Derivatives tied to uploads (virus scan lambdas touching blobs, etc.) | Drops or shrinks materially |

Operational spend then follows **§6.5–§6.6** (metadata-only + on-device retention).

### 6.5 Adopted model: pixels **on device only**, ~**7‑day local recycle**, **concise descriptors** in GCP

Evidence policy: originals stay **on supervisor phones/tablets**, deleted or recycled roughly **seven days after treatment completion**. Backend stores **low‑entropy metadata** adequate for auditing with **minimal Firestore/API cost**:

| Field group (conceptual schema) | Notes |
|---------------------------------|--------|
| Correlation IDs (`organizationId`, `outletId`, `washRecordId`, `vehicleId`, supervisor `userId`) | Joins dashboards + audits |
| **UTC timestamps** at each capture/sign-off milestone | Litigation timeline anchor |
| **Device binding**: stable handset identity (prefer **§6.5.1**, not IMEI-only) plus platform/model/OS | Matches physical device to submission |
| **Concise textual photo summary**: short taxonomy labels/codes per frame (e.g. `lh_rear_panel_swirl_notes`) stored as bounded strings/array | Mirrors what was photographed without blobs |
| Sign-off artefacts **by reference** (template version id + optional cryptographic hash commitments) | No images persisted server-side |
| **Optional consent** row for deferred **owner forward** workflows | Enables SMS/email/link share later |

**§6.5.1 Device identifier caveat (IMEI request)**  

| Reality | Recommendation |
|---------|----------------|
| Consumer **Android**: raw **IMEI** often **unavailable** to normal apps unless carrier-privileged or MDM-managed; treat `IMEI` as **nice-to-have** when MDM inventories supply it legitimately | Persist `device_stable_id` / enrolment salted UUID plus `model + osVersion + lastKnownAppVersion` |
| **iPad/iPhone**: IMEI **not exposed** | Use Apple-documented/vendor inventory ids from **MDM** + app enrolment pseudonym |
| **Privacy / DPIA** | Minimal necessary fields; segregate supervisory evidence devices from unrelated personal handset traffic policies |

Optional **forward descriptors + snapshots to registered owner**: usually **thin relay + messaging provider fees** (`Twilio/MessageBird/etc.` or SES) borne **when invoked**, pennies–low dollars per message band depending on MMS vs link strategy—**outside** GCP object storage recurring cost unless you purposely stage bytes temporarily.

---

### 6.6 Revised **GCP + Firebase (Blaze)** monthly bands — **§6.5 model**, ~7 500 visits/month

Metadata payload per wash remains typically **fractions‑of‑KiB to low KiB** (strings + identifiers + timestamps) versus multi‑MB blobs → **Firestore write pricing delta negligible** vs sane baseline API usage.

| Profile | **Google infra** indicative band (USD) | Typical drivers |
|---------|----------------------------------------|----------------|
| **Lean** | **~$18–95** | lean Cloud Run/functions + constrained Firestore read patterns |
| **Typical SMB** | **~$55–165** | Cloud SQL footprint *or* richer Firestore index fan-out + monitoring/backups/staging-lite |
| **Heavier footprint** | **~$115–295+** | HA SQL or multi-env parallelism, exploratory BigQuery, log volume/egress sprawl |

**Excluded:** sporadic **`forward‑to‑owner`** telco/email fees once live; Workspace mailboxes remain separate SKU if purchased.

Quantify precisely with [Pricing Calculator](https://cloud.google.com/products/calculator).

---

## 7. Enrollment procedures

### 7.1 First deployment (SUPER_ADMIN + initial org)

Designed for Snapview installers; adjust labels to match your actual admin tooling.

| Step | Actor | Actions |
|------|-------|---------|
| 1 | `SUPER_ADMIN` | Provision environment URLs, HTTPS, JWT secrets/sealed keys (`JWT_SECRET`, `JWT_REFRESH_SECRET` per environment—not committed). Confirm regional data residency stance. |
| 2 | `SUPER_ADMIN` | Bootstrap **tenant** + **organization** record for client; create **`outlets[]`** placeholders or first outlet IDs. Attach default **policy_version**. |
| 3 | `SUPER_ADMIN` | Create **`ORG_ADMIN` invite**: send magic link OR add Google SSO allow rule for privileged domain; never share raw super-admin credential with client unnecessarily. |
| 4 | `ORG_ADMIN` | Accept invite, enroll MFA provider if enabled, rotate temporary password if password-based onboarding was used. |
| 5 | `ORG_ADMIN` | Create supervisors + outlet managers; assign **`outletId`** per field role. Confirm supervisor cannot reach revenue endpoints (smoke probe). |

### 7.2 Add a staff user (`SUPERVISOR` or `OUTLET_MANAGER`)

| Step | Actor | Actions |
|------|-------|---------|
| 1 | `ORG_ADMIN` | Open **Team / Users** administration (once UI exists); choose role and outlet pairing. |
| 2 | `ORG_ADMIN` | Send invite email or SSO domain auto-provision workflow. Record effective start date / employment status if HR integrated later. |
| 3 | New user | First login establishes session; password policy enforced; optional device pinning for tablets. |

**Outlet managers** must **not** see user administration UI flows; backend must return `403` on lifecycle routes.

### 7.3 Open a **new outlet** (upgrade scenario)

| Step | Actor | Actions |
|------|-------|---------|
| 1 | `ORG_ADMIN` (or delegated flow via Snapview contractual SOP with `SUPER_ADMIN`) | Create new `outlet` record; timezone, tax locale, outlet tariff catalog defaults. |
| 2 | `ORG_ADMIN` | Assign supervisors/managers scoped to **new outlet**; migrate rosters/export templates in Drive checklist if operational team requires. |
| 3 | `ORG_ADMIN` | Validate supervisors **cannot view revenue reporting** accidentally (but **can** see outlet tariffs); run policy smoke test after version bumps. |

### 7.4 Offboarding / suspension

| Trigger | Responsible | System actions |
|---------|-------------|----------------|
| Quit / fraud suspicion | `ORG_ADMIN` | Set `User.isActive = false`; set optional `revokedAt`; revoke refresh tokens bucket entry; force sign-out on shared tablets; re-provision device sessions if needed. |

### 7.5 What **not** to do during initial deployment

| Anti-pattern | Why |
|--------------|-----|
| Grant `SERVICE_AGENT` / `READ_ONLY_AUDITOR` / `REGIONAL_MANAGER` “just because” | Requirement: **blocked enrollment** until policy extends beyond zero-capability stubs. |
| Let outlet managers silently create accounts | Requirement: escalate to **`ORG_ADMIN`**. |
| Store raw passwords anywhere except hashed | Already aligned with bcrypt path in backend auth docs. |

---

## 8. Traceability checklist (supervisor litigation / ops posture — **§6.5 aligned**)

Centrally logged (GCP) **without** retaining vehicle photos:

- **Capture events** keyed to **`vehicleId`** + **`washRecordId`** + **`outletId`** + supervisor **`userId`**, plus **UTC timestamps** per checklist phase.
- **Device binding**: stable handset identifier ensemble (`device_stable_id` / enrolment pseudonym **and** optionally MDM/asset/IMEI when lawfully disclosed—**§6.5.1**).
- **Concise textual synopsis** aligned to framed shots (`photo_slot` taxonomy + terse free-text capped length) so auditors know *what was imaged*.
- Customer acknowledgment **signature / checkbox + wording version** retained server-side references.
- **Immutable audit logs** (`AuditService`-style paths) mirroring completions.
- **Local-only pixels** remain on handset until organisational wipe policy (**~7 day** guideline); counsel / ops owns whether **offline export** duplicates are required contracts-wise.
- **Optional forward consent** persisted if eventually sharing descriptors/MMS/email with registered owner (**provider fees orthogonal to object storage tiers**).

Drive alone stays optional for human artefacts; cryptographic receipt strategy still recommended for server acknowledgements post-sign-off.

---

## 9. Next engineering tasks (mapping doc → code—not implemented here)

Until implemented explicitly in services:

- Central **permissions resolver** middleware for API routes keyed by verbs/resources (e.g. `revenue.report.read`).
- Enrollment UI guarded to roles per §§2–7.
- Block create-user APIs for forbidden roles (`OUTLET_MANAGER` creating users).
- Versioned **`policy_documents`** seeded at install; migration path on new outlets.
- **Capture-metadata** schema enforcing **taxonomy + handset binding** + TTL reminders on devices (§§6.5–8).

Refer to [`../.kiro/specs/car-wash-management-platform/requirements.md`](../.kiro/specs/car-wash-management-platform/requirements.md) for broader platform requirements cohesion.

---

## Document control

| Version | Date | Notes |
|---------|------|-------|
| 0.1 | 2026-05-23 | Initial governance + enrollment SOP authored from stakeholder requirements |
| 0.2 | 2026-05-23 | §1 decisions locked (break-glass, single org admin, supervisor scope, tariffs vs revenue, no PIN-as-user, `REGIONAL_MANAGER` blocked); §6.1 Parquet vs SQL; §6.2 Google cost scenario |
| 0.3 | 2026-05-23 | §6.3 AWS stack mapping + same‑scale indicative cost bands vs GCP |
| 0.4 | 2026-05-23 | §6.4 Photo-free architectures: indicative cost bands + evidence trade-offs |
| 0.5 | 2026-05-23 | §6.5–6.6 on-device imagery + descriptive telemetry + IMEI caveat + revised GCP cost bands; §§2.4–8 synced |

See §1 for confirmed policy; next step is acceptance criteria (“Given/When/Then”) for RBAC QA automation.

