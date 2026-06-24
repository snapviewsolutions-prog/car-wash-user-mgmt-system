# Car Wash × SnapView — architecture alignment & implementation plan

This document is derived from **read-only inspection** of:

- `D:\Github\snapview\core-platform` — README, SAM template, ingestion/config layout
- `D:\Github\snapview\ui-mobile` — README, Flutter layering, `BackendGateway`, HTTP client, Cognito hooks

Nothing in those repositories was modified. Use this as an internal roadmap for the **carwashapp** codebase.

---

## 1. What SnapView already standardizes on

### 1.1 Core Platform (`core-platform`)

- **AWS SAM**, **Python 3.12** Lambda functions, regional deployment.
- **Single S3 bucket per customer** (`BucketName` = `CustomerId`) with explicit **prefix taxonomy** (`config/users/…`, `config/configs/…`, `raw/…`, `analytics/…`, `dlq/…`, …) — see `aws-sam/template.yaml`.
- Optional **AnalyticsMode**: direct Parquet from S3 vs **Athena**.
- **Auth**: `UseCognitoAuth` toggles Cognito JWT validation vs demo auth; Lambdas receive `COGNITO_USER_POOL_ID`, `COGNITO_CLIENT_ID`, `COGNITO_REGION`.
- **Correlation IDs**, tracing enabled on functions.
- Docs describe **fact_events schema** (`schemas/`), contract tests (`TC-*`).

### 1.2 UI Mobile (`ui-mobile`)

- **Flutter** application with documented **SRS / TDD / test-case traceability**.
- **`BackendGateway` abstraction**: auth, consolidated config fetch, analytics/dashboard, SDUI payloads (Protobuf).
- **`HttpBackendGateway`**: executes against deployment base URL (`execute-api` style); optional Cognito-driven login with install-time persisted pool/client/region IDs.
- **Layer-first tests**: `test/domain`, `test/data`, `test/presentation`, `integration_test/`.
- **Quality gates**: `flutter analyze`, `flutter test`, coverage thresholds per docs.

---

## 2. Current carwash stack (baseline)

| Area | Today | SnapView-aligned target |
|------|--------|---------------------------|
| Object storage | **S3-only** adapter + dev/test memory | Prefix layout under SnapView naming; IAM least-privilege |
| API runtime | Express monolith (`packages/api`) | Keep for speed **or** split read/write Lambda behind API GW (later) |
| Data | **`InMemoryDb`** | Persisted store (RDS or DynamoDB) + optional Athena for reporting |
| Auth | JWT minted by API (`bcrypt` users) | **Amazon Cognito** user pools (+ optional federation) like SnapView SAM flag |
| Mobile | Expo RN (`packages/mobile`) | Keep **or** new Flutter shell sharing gateway patterns |
| Redis / Bull | In-process queue adapter | ElastiCache; consider SQS for workers if you converge on SAM workers |
| IaC | Informal docs | SAM/CDK stacks under SnapView conventions (`CustomerId`, env params) |

---

## 3. Implementation plan (phased)

### Phase A — Foundations (complete / in progress)

- [x] **Remove Google Drive** — S3 (+ Jest-only memory adapter) exclusively.
- [x] Persist **opaque object key** on `ImageRecord.storageFileId` and resolve deletes via **`s3://` + key** helpers.
- [ ] **Operational hardening**: formalize IAM policy snippets, KMS choice, lifecycle rules on the wash-media prefix.

### Phase B — Persistence (highest ROI)

Replace `InMemoryDb` with AWS-backed repositories while keeping **`/api/v1/*` contracts**:

1. **Choose store**: RDS PostgreSQL/Aurora (relational fit for washes/customers/outlets) *or* DynamoDB (pure serverless parity with Lambda).
2. **Connection pattern**: RDS Proxy + ECS task IAM auth *or* Supabase-style URL from Secrets Manager — match SnapView secret handling (`TokenSecret`/SSM analogue).
3. **Migrations**: single schema with `tenantId`/`organizationId`/`outletId` retained (already in domain models).
4. **Tests**: contract tests unchanged at HTTP boundary; repositories get integration tests with LocalStack RDS substitute or ephemeral DB container.

### Phase C — Identity

1. Provision **Cognito User Pool + App Client** in the SnapView account (reuse SAM patterns from core-platform).
2. **Option 1**: API validates Cognito JWTs only (Firebase-style replacement).  
   **Option 2**: Hybrid — Cognito login + backend issues shortened session JWT (current behaviour) for kiosk/PIN workflows.
3. Update **mobile** install flow analogous to SnapView `installation_setup_screen` — base URL + optional Cognito IDs from build-time/flavor configs.

### Phase D — Ingress & compute

Minimal path aligned with existing Express app:

1. Containerize **`packages/api`**, deploy to **App Runner or ECS Fargate** behind **ALB** (or HTTP API GW + VPC link if you insist on GW-only edge).
2. Move static env to **Secrets Manager**; task role for S3/Redis invocation.

Alternative “full SnapView”:

1. Decompose hotspots (image upload/sign, dashboard aggregation) into **Python Lambdas** using the same VPC + S3 bucket as SAM template.
2. Express becomes BFF **or** is retired gradually.

### Phase E — Observability & quality

Match **ui-mobile** discipline for this repo:

- Trace IDs on API logs (parity with SnapView “correlation”).
- Raise automated test gates in CI mirroring **`flutter analyze` / `flutter test`** with **`npm run typecheck` / `npm test`** and coverage thresholds where practical.

---

## 4. Open decisions (explicit)

| Topic | Choices |
|-------|---------|
| Primary DB | Aurora PostgreSQL vs DynamoDB |
| Compute | ECS/App Runner vs mostly-Lambda SAM |
| Mobile | Stay on Expo vs align new Flutter thin client |
| Reporting | RDS SQL vs Athena on exported facts |

---

## 5. Immediate next engineer actions

1. Create **Terraform/CDK/SAM sibling** artifact in `carwashapp` that provisions: S3 bucket, ElastiCache, Cognito skeleton, ECS service — parameterised like `CustomerId` in SnapView SAM (read-only mirror of conventions, not copying proprietary code).
2. Run **`npm run test`** and smoke **`npm run dev`** with `.env` against a dev bucket in the SnapView account.
3. Start **repository interface** abstraction over `InMemoryDb` tables to swap implementations without touching controllers.

---

### Full program (all stakeholder flows + APK deliverables)

Client **UI/UX** MUST follow the **black + gold (`#FFD700`) / amber-hover (`#FDB931`)** look and layout of **`demo_code/car-wash-user-mgmt-system/`** (see **Part AX** in the master plan for tokens and patterns).

See **[`GAP_CLOSURE_AND_APK_DELIVERABLE_MASTER_PLAN.md`](./GAP_CLOSURE_AND_APK_DELIVERABLE_MASTER_PLAN.md)** for the exhaustive phased backlog (Cognito, per-customer S3 isolation, RDS, enrollment, biometric/PIN gate, supervisor pipeline, WhatsApp/backend notifications, retention from treatment completion, six-segment capture + HF/VLM, security/QA, and signed **APK** packaging).
