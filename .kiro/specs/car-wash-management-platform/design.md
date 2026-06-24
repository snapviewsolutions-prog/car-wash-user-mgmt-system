# Design Document — Car Wash Management Platform

## Overview

The Car Wash Management Platform is a multi-tenant, multi-outlet system built on a clean layered architecture. It comprises a versioned Node.js REST API, a React Native (Expo) mobile app for service personnel, a React web admin UI, blob storage on **Amazon S3**, and an isolated async AI image-processing service backed by Redis/Bull queues.

All client traffic flows through the REST API at `/api/v1/`. No client component accesses S3 buckets, inference APIs, or the database directly outside the adapters the API owns. Every persisted entity carries the six mandatory metadata fields: `tenantId`, `organizationId`, `outletId`, `createdBy`, `createdAt`, `updatedAt`.
---

## Architecture

### System Layers

```
┌─────────────────────────────────────────────────────────────────┐
│  Clients                                                        │
│  ┌──────────────────────┐   ┌──────────────────────────────┐   │
│  │  Mobile App          │   │  Web Admin UI                │   │
│  │  React Native (Expo) │   │  React (TypeScript)          │   │
│  │  TypeScript          │   │  Vite / React Router         │   │
│  └──────────┬───────────┘   └──────────────┬───────────────┘   │
└─────────────┼────────────────────────────────┼──────────────────┘
              │  HTTPS / JWT                   │  HTTPS / JWT
              ▼                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  API Layer  (Node.js / Express / TypeScript)                    │
│  /api/v1/                                                       │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────────────┐  │
│  │  Auth    │ │  Wash    │ │  Image   │ │  Admin / Report  │  │
│  │  Router  │ │  Router  │ │  Router  │ │  Router          │  │
│  └────┬─────┘ └────┬─────┘ └────┬─────┘ └────────┬─────────┘  │
│       └────────────┴────────────┴─────────────────┘            │
│                          │                                      │
│  ┌───────────────────────▼──────────────────────────────────┐  │
│  │  Middleware: AuthGuard · RoleGuard · TenantIsolation      │  │
│  │             RequestId · ValidationPipe · ErrorHandler     │  │
│  └───────────────────────┬──────────────────────────────────┘  │
│                          │                                      │
│  ┌───────────────────────▼──────────────────────────────────┐  │
│  │  Service Layer                                            │  │
│  │  AuthService · WashService · CustomerService             │  │
│  │  ImageService · ReportService · AuditService             │  │
│  │  NotificationService · PricingService · RetentionService │  │
│  └───────────────────────┬──────────────────────────────────┘  │
│                          │                                      │
│  ┌───────────────────────▼──────────────────────────────────┐  │
│  │  Repository Layer (Data Access)                           │  │
│  │  WashRepository · CustomerRepository · ImageRepository   │  │
│  │  AuditRepository · OutletRepository · UserRepository     │  │
│  └───────────────────────┬──────────────────────────────────┘  │
│                          │                                      │
│  ┌───────────────────────▼──────────────────────────────────┐  │
│  │  Persistence adapters · AIQueueAdapter                    │  │
│  │  StorageProvider (S3) · PlateRecognizerAdapter            │  │
│  │  · MessagingAdapter                                      │  │
│  └──────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
              │                    │                    │
              ▼                    ▼                    ▼
       In-memory domain      Amazon S3            Redis / Bull
       data (migrate to      bucket               (queues)
       RDS / DynamoDB)
                                                      │
                                                      ▼
                                              AIService Workers
                                              (HuggingFace)
```

---

## Components and Interfaces

### 1. API Backend (`packages/api`)

**Technology:** Node.js 20, Express 5, TypeScript 5, AWS SDK for JavaScript v3 (`@aws-sdk/client-s3`), Bull (Redis-backed queue)

**Directory structure:**
```
packages/api/
  src/
    config/           # env validation, app bootstrap
    middleware/       # authGuard, roleGuard, tenantIsolation, requestId, errorHandler
    modules/
      auth/           # AuthController, AuthService, JwtStrategy, GoogleOAuthStrategy
      wash/           # WashController, WashService, WashRepository
      customer/       # CustomerController, CustomerService, CustomerRepository
      image/          # ImageController, ImageService, ImageRepository
      outlet/         # OutletController, OutletService, OutletRepository
      report/         # ReportController, ReportService
      audit/          # AuditController, AuditService, AuditRepository
      pricing/        # PricingController, PricingService, PricingRepository
      notification/   # NotificationService
      retention/      # RetentionScheduler, RetentionService
    adapters/
      storage/        # StorageProvider interface + S3StorageProvider (+ test Memory provider)
      ai/             # AIQueueAdapter
      plate/          # PlateRecognizerAdapter
      messaging/      # MessagingAdapter (WhatsApp / configurable)
    repositories/     # Firestore base repository
    shared/           # domain types, errors, pagination, response envelope
  test/
    unit/
    integration/
    property/
```

**Key middleware chain (per request):**
1. `requestIdMiddleware` — attaches `X-Request-Id` UUID
2. `authGuard` — validates JWT, attaches `AuthContext` (`userId`, `tenantId`, `organizationId`, `outletId`, `role`)
3. `tenantIsolationMiddleware` — verifies resource `tenantId`/`outletId` matches `AuthContext`
4. `roleGuard` — checks role hierarchy against endpoint requirement
5. `validationPipe` — validates request body/params against Zod schema
6. Route handler → Service → Repository
7. `errorHandler` — maps domain errors to HTTP responses, strips stack traces

**Browser clients:** Express enables `cors()` for API access from Vite-hosted dev origins; tighten allow-lists per environment in deployment.

---

### 2. Mobile App (`packages/mobile`)

**Technology:** React Native (Expo SDK 51), TypeScript, Expo Camera, Expo SecureStore, React Query, Zustand

**Directory structure:**
```
packages/mobile/
  src/
    screens/          # EntryScreen, QueueScreen, ImageCaptureScreen, LoginScreen
    components/       # QueueItem, SyncStatusBar, ConflictModal, ConnectivityBadge
    services/
      api/            # typed API client (wraps fetch, attaches JWT)
      sync/           # SyncQueue, SyncWorker, ConflictResolver
      camera/         # CameraService (SHA-256 checksum, compression)
      auth/           # SecureTokenStore, GoogleSignIn
    store/            # Zustand slices: auth, queue, connectivity
    hooks/            # useConnectivity, useSyncQueue, useWashQueue
    navigation/       # RootNavigator, TabNavigator
```

**Offline-first flow:**
1. All mutating operations are written to `SyncQueue` (AsyncStorage) first.
2. `SyncWorker` monitors connectivity via `NetInfo`; when online, drains the queue in FIFO order.
3. Each operation carries a `localId` (UUID) for deduplication; the server returns the canonical `id`.
4. Checksum deduplication: before enqueuing an image upload, the worker checks whether an entry with the same SHA-256 checksum already exists in the queue or has been successfully uploaded.
5. On conflict (server state differs from local queued state), `ConflictResolver` surfaces both states to the user via `ConflictModal`.

---

### 3. Web Admin UI (`packages/web`)

**Technology:** React 18, TypeScript, Vite, React Router v6, React Query, Tailwind CSS

**Directory structure:**
```
packages/web/
  src/
    pages/            # DashboardPage, OutletsPage, UsersPage, ReportsPage, AuditPage
    components/       # DataTable, RevenueChart, RoleSelector, DateRangePicker
    services/
      api/            # typed API client
      auth/           # GoogleOAuthFlow, TokenRefresh
    store/            # auth context, outlet context
    hooks/            # useReports, useAuditLog, useOutlets
```

---

### 4. StorageProvider Abstraction (`packages/api/src/adapters/storage`)

```typescript
export interface StorageProvider {
  uploadFile(params: UploadParams): Promise<StorageFile>;
  deleteFile(fileId: string): Promise<void>;
  generateSignedUrl(fileId: string, expiresInSeconds: number): Promise<string>;
  archiveFile(fileId: string): Promise<void>;
  moveToColdStorage(fileId: string): Promise<void>;
}

export interface UploadParams {
  fileBuffer: Buffer;
  mimeType: string;
  fileName: string;
  outletId: string;
  washId: string;
  imageCategory: ImageCategory;
}

export interface StorageFile {
  fileId: string;
  storageUri: string;
  sizeBytes: number;
}
```

`S3StorageProvider` implements this interface against Amazon S3. Bucket, region, and optional key prefix come from environment variables; credentials follow the SDK default chain (ECS task role, etc.). Automated tests (`NODE_ENV=test`) use `MemoryStorageProvider` so suites do not require live AWS credentials.

---

### 5. AIService (`packages/ai-service`)

**Technology:** Node.js 20, TypeScript, Bull, HuggingFace Inference SDK

**Directory structure:**
```
packages/ai-service/
  src/
    workers/          # ImageAnalysisWorker (Bull worker)
    processors/       # VehicleConditionProcessor, DamageDetectionProcessor
    adapters/         # HuggingFaceAdapter (model selection via env var)
    queue/            # JobQueue (Bull), RetryPolicy (exponential back-off)
    models/           # AIJobPayload, AIResult
```

**Job lifecycle:**
1. API enqueues `{ imageId, washId, imageCategory, storageUri }` to Bull queue `ai-processing`.
2. `ImageAnalysisWorker` picks up the job, calls `HuggingFaceAdapter.analyze()`.
3. On success: updates `ImageRecord` with `{ modelVersion, processingTimestamp, confidenceScore, processingId }`.
4. On failure: retries up to 3 times with exponential back-off (1s, 2s, 4s); marks job `failed` after exhaustion.
5. All job events (enqueued, started, completed, failed) emit structured log entries.

Model selection: `HUGGINGFACE_MODEL_ID` env var; `HuggingFaceAdapter` reads this at runtime, making model upgrades a configuration change.

---

## Data Models

### BaseEntity (all persisted documents inherit these fields)

```typescript
interface BaseEntity {
  tenantId: string;
  organizationId: string;
  outletId: string;
  createdBy: string;       // userId
  createdAt: Timestamp;    // server-side UTC
  updatedAt: Timestamp;    // server-side UTC
}
```

### User

```typescript
interface User extends BaseEntity {
  userId: string;
  email: string;
  displayName: string;
  passwordHash?: string;   // bcrypt, per-record salt; null for OAuth-only users
  role: Role;
  isActive: boolean;
  revokedAt?: Timestamp;
  lastLoginAt?: Timestamp;
}

type Role =
  | 'SUPER_ADMIN'
  | 'ORG_ADMIN'
  | 'REGIONAL_MANAGER'
  | 'OUTLET_MANAGER'
  | 'SUPERVISOR'
  | 'SERVICE_AGENT'
  | 'READ_ONLY_AUDITOR';

// Role hierarchy (higher index = higher authority)
const ROLE_HIERARCHY: Role[] = [
  'READ_ONLY_AUDITOR',
  'SERVICE_AGENT',
  'SUPERVISOR',
  'OUTLET_MANAGER',
  'REGIONAL_MANAGER',
  'ORG_ADMIN',
  'SUPER_ADMIN',
];
```

### Customer

```typescript
interface Customer extends BaseEntity {
  customerId: string;
  name: string;
  phone: string;           // 10 decimal digits
  consentFlags: ConsentFlags;
  isAnonymised: boolean;
  anonymisedAt?: Timestamp;
}

interface ConsentFlags {
  marketingConsent: boolean;
  dataRetentionConsent: boolean;
  updatedAt: Timestamp;
}
```

### Vehicle

```typescript
interface Vehicle extends BaseEntity {
  vehicleId: string;
  customerId: string;
  plateNumber: string;     // [A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}
  category: VehicleCategory;
  make?: string;
  model?: string;
}

type VehicleCategory = '2-Wheeler' | 'Hatchback' | 'Sedan' | 'SUV' | 'MPV';
```

### WashRecord

```typescript
interface WashRecord extends BaseEntity {
  washId: string;
  vehicleId: string;
  customerId: string;
  plateNumber: string;
  vehicleCategory: VehicleCategory;
  serviceType: ServiceType;
  assignedStaff: string;   // userId
  status: WashStatus;
  price: number;           // resolved from PricingRule at creation time
  paymentMethod?: PaymentMethod;
  amountPaid?: number;
  startTime?: Timestamp;
  endTime?: Timestamp;
  cancelledAt?: Timestamp;
  deadline: Timestamp;
  deadlineWarning: boolean;
  remarks?: string;
  notificationSentAt?: Timestamp;
  notificationOutcome?: 'success' | 'failed';
  imageIds: string[];
}

type WashStatus = 'Pending' | 'In-Progress' | 'Completed' | 'Cancelled';
type ServiceType = 'Full Wash' | 'Body Wash';
type PaymentMethod = 'Cash' | 'UPI';

// Valid transitions
const VALID_TRANSITIONS: Record<WashStatus, WashStatus[]> = {
  'Pending':     ['In-Progress', 'Cancelled'],
  'In-Progress': ['Completed', 'Cancelled'],
  'Completed':   [],
  'Cancelled':   [],
};
```

### ImageRecord

```typescript
interface ImageRecord extends BaseEntity {
  imageId: string;
  washId: string;
  customerId: string;
  capturedBy: string;      // userId
  deviceId: string;
  imageCategory: ImageCategory;
  checksum: string;        // SHA-256 hex
  storageFileId: string;   // opaque ID from StorageProvider
  processingStatus: 'pending' | 'processing' | 'completed' | 'failed';
  retentionExpiry: Timestamp;  // >= createdAt + 90 days
  isDeleted: boolean;
  deletedAt?: Timestamp;
  deletedBy?: string;
  // AI results (populated by AIService)
  modelVersion?: string;
  processingTimestamp?: Timestamp;
  confidenceScore?: number;
  processingId?: string;
}

type ImageCategory = 'onboarding' | 'pre-wash' | 'post-wash' | 'damage-evidence';
```

### AuditLog

```typescript
interface AuditLog {
  auditId: string;
  tenantId: string;
  organizationId: string;
  outletId: string;
  userId: string;
  actionType: AuditActionType;
  resourceId: string;
  resourceType: string;
  metadata?: Record<string, unknown>;  // previous/new values for pricing changes etc.
  ipAddress: string;
  timestamp: Timestamp;
  // AuditLog entries are NEVER updated or deleted
}

type AuditActionType =
  | 'USER_LOGIN' | 'USER_LOGIN_FAILED' | 'USER_LOGOUT'
  | 'ROLE_GRANTED' | 'ROLE_REVOKED'
  | 'WASH_CANCELLED'
  | 'IMAGE_DELETED' | 'IMAGE_ARCHIVED'
  | 'CUSTOMER_EXPORTED' | 'CUSTOMER_DELETED'
  | 'RETENTION_POLICY_MODIFIED'
  | 'OUTLET_OWNERSHIP_CHANGED'
  | 'PRICING_RULE_CREATED' | 'PRICING_RULE_UPDATED' | 'PRICING_RULE_DELETED'
  | 'NOTIFICATION_FAILED';
```

### PricingRule

```typescript
interface PricingRule extends BaseEntity {
  ruleId: string;
  vehicleCategory: VehicleCategory;
  serviceType: ServiceType;
  price: number;
  isActive: boolean;
}
```

### SyncQueueEntry (Mobile App — local only)

```typescript
interface SyncQueueEntry {
  localId: string;         // UUID, deduplication key
  operationType: 'CREATE_WASH' | 'UPDATE_WASH_STATUS' | 'UPLOAD_IMAGE';
  payload: unknown;
  checksum?: string;       // SHA-256 for image uploads
  status: 'pending' | 'in-flight' | 'completed' | 'failed';
  retryCount: number;
  createdAt: number;       // epoch ms
  lastAttemptAt?: number;
}
```

---

## API Interfaces

### Authentication

```
POST   /api/v1/auth/kiosk              # { accessPin } → JWT + refresh (no prior JWT; Requirement 20)
POST   /api/v1/auth/login              # username/password → JWT + refresh token
POST   /api/v1/auth/google             # Google OAuth2 code → JWT + refresh token
POST   /api/v1/auth/refresh            # refresh token → new JWT
POST   /api/v1/auth/logout             # revoke refresh token
```

### Wash Lifecycle

```
POST   /api/v1/washes                  # create WashRecord (SERVICE_AGENT+) — accepts optional remarks, optional deliveryDeadlineTime (HH:mm)
GET    /api/v1/washes/queue            # paginated queue: Pending + In-Progress (+ customerPhone enrichment when eligible)
PATCH  /api/v1/washes/:washId          # patch remarks without status change (SERVICE_AGENT+)
PUT    /api/v1/washes/:washId/status   # transition WashStatus; body may include remarks (SERVICE_AGENT+)
POST   /api/v1/washes/:washId/notify   # send customer notification (SERVICE_AGENT+)
GET    /api/v1/washes/stream           # SSE outlet queue — authBearer or ?access_token= (see §Real-Time Queue Updates)
```

### Customers & Vehicles

```
GET    /api/v1/customers/lookup?plateNumber=<plate>  # lookup by plate for outlet (SERVICE_AGENT+)
GET    /api/v1/customers/:customerId   # get customer (SUPERVISOR+)
POST   /api/v1/customers/:customerId/export   # export all data (ORG_ADMIN+)
DELETE /api/v1/customers/:customerId          # anonymise + schedule deletion (ORG_ADMIN+)
PATCH  /api/v1/customers/:customerId/consent  # update consent flags (ORG_ADMIN+)
```

### Images

```
POST   /api/v1/images/upload           # upload image with checksum (SERVICE_AGENT+)
GET    /api/v1/images/:imageId         # get ImageRecord (SUPERVISOR+)
GET    /api/v1/images/:imageId/ai      # get AI result (SUPERVISOR+)
DELETE /api/v1/images/:imageId         # soft-delete (ORG_ADMIN+)
```

### Plate Recognition (proxied)

```
POST   /api/v1/plates/recognize        # JSON { imageBase64 } → forwarded to PlateRecognizer (SERVICE_AGENT+)
```

### Pricing (standalone router — `packages/api`)

```
GET    /api/v1/pricing/rules           # list active rules for auth user's outlet (SERVICE_AGENT+) — Requirement 17.6
POST   /api/v1/pricing/rules           # create rule (ORG_ADMIN+)
PUT    /api/v1/pricing/rules/:ruleId   # update rule (ORG_ADMIN+)
DELETE /api/v1/pricing/rules/:ruleId   # delete rule (ORG_ADMIN+)
```

_Outlet CRUD endpoints may live under `/api/v1/outlets` when implemented in the Outlet module._

### Outlets (when implemented alongside pricing)

```
GET    /api/v1/outlets                 # list outlets (REGIONAL_MANAGER+)
POST   /api/v1/outlets                 # create outlet (ORG_ADMIN+)
PATCH  /api/v1/outlets/:outletId       # update outlet (OUTLET_MANAGER+)
```

### Reports

```
GET    /api/v1/reports/revenue         # revenue summary (SUPERVISOR+)
GET    /api/v1/reports/transactions    # paginated completed washes (SUPERVISOR+)
GET    /api/v1/reports/transactions/pdf # PDF export (OUTLET_MANAGER+)
```

### Audit

```
GET    /api/v1/audit                   # paginated audit log (READ_ONLY_AUDITOR+)
```

### Users & Roles

```
GET    /api/v1/users                   # list users (ORG_ADMIN+)
POST   /api/v1/users/:userId/roles     # grant role (ORG_ADMIN+)
DELETE /api/v1/users/:userId/roles/:role # revoke role (ORG_ADMIN+)
```

### System

```
GET    /api/v1/health                  # health check (public)
```

### Response Envelope (all list endpoints)

```typescript
interface PaginatedResponse<T> {
  data: T[];
  page: number;
  pageSize: number;
  totalCount: number;
  totalPages: number;
}
```

### Error Response

```typescript
interface ErrorResponse {
  code: string;
  message: string;
  fields?: Array<{ field: string; reason: string }>;  // 422 only
}
```

---

## Error Handling

| Scenario | HTTP Status | Notes |
|---|---|---|
| Invalid JWT / expired | 401 | `code: AUTH_INVALID_TOKEN` |
| Revoked session | 401 | `code: AUTH_SESSION_REVOKED` |
| Insufficient role | 403 | `code: RBAC_INSUFFICIENT_ROLE` |
| Cross-outlet access | 403 | `code: ISOLATION_VIOLATION` |
| Damage-evidence deletion in retention | 403 | `code: RETENTION_PROTECTED` |
| Payload validation failure | 422 | includes `fields` array |
| Invalid WashStatus transition | 409 | `code: WASH_INVALID_TRANSITION` |
| Missing pricing rule | 422 | `code: PRICING_RULE_NOT_FOUND` |
| Checksum mismatch | 422 | `code: IMAGE_CHECKSUM_MISMATCH` |
| Messaging provider failure | 502 | `code: NOTIFICATION_PROVIDER_ERROR` |
| Internal server error | 500 | no stack trace exposed |

All errors include `X-Request-Id` in the response header for log correlation.

---

## Security Design

### JWT Flow

```
Client → POST /api/v1/auth/login OR /api/v1/auth/kiosk
       ← { accessToken (24h), refreshToken (30d) }

Client → GET /api/v1/washes/queue  [Authorization: Bearer <accessToken>]
       ← 200 / 401

Client → GET /api/v1/washes/stream?access_token=<accessToken>   # SSE fallback OR use Bearer when supported by client runtime
       ← text/event-stream

Client → POST /api/v1/auth/refresh  [body: { refreshToken }]
       ← { accessToken (new 24h) }
```

Refresh tokens are stored in Firestore with `revokedAt` support. `authGuard` checks the revocation list on every request.

### Password Storage

Passwords are hashed with `bcrypt` (cost factor 12) with a per-record salt. Raw passwords are never logged or stored.

### Secrets

Required secrets (`JWT_SECRET`, `JWT_REFRESH_SECRET`, `PLATERECOGNIZER_TOKEN`, `HUGGINGFACE_API_KEY`, `MESSAGING_API_KEY`, `REDIS_URL`; plus `AWS_REGION` and `AWS_S3_BUCKET` when not in test) are validated at startup (Requirement 4.4).

**Kiosk bootstrap (Requirements 20–21):**

- `KIOSK_ACCESS_PIN` — kiosk PIN gate; omission uses a documented development default only outside production.
- `KIOSK_AGENT_EMAIL` / `DEMO_AGENT_EMAIL` — resolves the seeded SERVICE_AGENT principal that receives kiosk-issued JWTs.

**Plate adapter dev fallbacks:**

- Plate recognition code may honour `PLATE_RECOGNIZER_TOKEN` / `PLATE_RECOGNIZER_URL` when present alongside the formally required `PLATERECOGNIZER_TOKEN` naming in `packages/api`.

---

## Retention and Archival Flow

```
Image uploaded
  → ImageRecord created (retentionExpiry = now + 90 days)
  → AI job enqueued

RetentionScheduler (cron: every 24h)
  → query ImageRecords where retentionExpiry <= now AND isDeleted = false
  → for each: StorageProvider.moveToColdStorage(fileId)
  → update ImageRecord.isDeleted = true, deletedAt = now
  → write AuditLog entry

Permanent deletion (ORG_ADMIN explicit action)
  → if damage-evidence AND retentionExpiry > now → 403
  → else: StorageProvider.deleteFile(fileId)
  → write AuditLog entry
```

---

## Real-Time Queue Updates

Server-Sent Events are exposed at `GET /api/v1/washes/stream`.

- `authAllowQueryBearer` mounts only on this route: if `Authorization` is absent but `access_token=<jwt>` is present, middleware copies the JWT into an equivalent `Bearer` header before delegating to `authGuard`; otherwise clients send `Authorization` as usual.
- `tenantIsolationMiddleware` validates the outbound stream scope based on authenticated context.
- Producers SHOULD prefer header-based JWT transport — query tokens are easier to leak through logs, referrers, and browser history.

When any WashRecord for the outlet updates, emitter code emits the updated wash JSON on `washUpdated`; consumers should reconcile local queue state accordingly (Requirements 7.2–7.6).

---

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system — essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

---

### Property 1: Entity Metadata Completeness

*For any* entity persisted by the API (WashRecord, Customer, Vehicle, ImageRecord, PricingRule, AuditLog), the serialized document must contain non-null values for `tenantId`, `organizationId`, `outletId`, `createdBy`, `createdAt`, and `updatedAt`.

**Validates: Requirements 1.1**

---

### Property 2: Tenant and Outlet Isolation

*For any* authenticated user U with `(tenantId_U, outletId_U)` and any resource R with `(tenantId_R, outletId_R)`, if `tenantId_U ≠ tenantId_R` or `outletId_U ≠ outletId_R` (and U does not hold `REGIONAL_MANAGER` for R's org or `SUPER_ADMIN`), then the API must return HTTP 403 for any read or write request targeting R.

**Validates: Requirements 1.2, 1.3, 1.6**

---

### Property 3: Role Hierarchy Enforcement

*For any* user with role R and any endpoint requiring minimum role R', if R appears below R' in the role hierarchy `[READ_ONLY_AUDITOR, SERVICE_AGENT, SUPERVISOR, OUTLET_MANAGER, REGIONAL_MANAGER, ORG_ADMIN, SUPER_ADMIN]`, then the API must return HTTP 403.

**Validates: Requirements 3.1, 3.2, 3.3**

---

### Property 4: JWT Expiry Invariant

*For any* JWT issued by the API, the difference between the `exp` claim and the `iat` claim must be at most 86,400 seconds (24 hours).

**Validates: Requirements 2.2**

---

### Property 5: Refresh Token Round-Trip

*For any* valid, non-revoked refresh token issued by the API, exchanging it via `POST /api/v1/auth/refresh` must produce a new access JWT whose `exp − iat ≤ 86,400` seconds and whose `userId` and `tenantId` claims match the original token's claims.

**Validates: Requirements 2.4**

---

### Property 6: Login Audit Coverage

*For any* login attempt (whether successful or failed) against `POST /api/v1/auth/login` or `POST /api/v1/auth/google`, exactly one AuditLog entry of type `USER_LOGIN` or `USER_LOGIN_FAILED` must be created, containing the user identifier, timestamp, IP address, and outcome.

**Validates: Requirements 2.7**

---

### Property 7: Input Validation — Plate and Phone

*For any* vehicle entry request, if the `plateNumber` field does not match `^[A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}$` or the `phone` field is not exactly 10 decimal digits, the API must return HTTP 422 with a structured error body containing a `fields` array identifying the offending field(s). Conversely, for any request where both fields conform to their patterns, the API must not reject the request on those grounds.

**Validates: Requirements 5.3, 5.4**

---

### Property 8: WashRecord Creation Invariants

*For any* valid vehicle entry request submitted by an authenticated SERVICE_AGENT, the API must create a WashRecord with `status = 'Pending'`, `outletId` equal to the agent's `outletId`, `createdBy` equal to the agent's `userId`, `createdAt` equal to the server-side UTC timestamp, and `price` equal to the outlet's configured price for the submitted `vehicleCategory` and `serviceType`.

**Validates: Requirements 5.1, 5.7, 5.8**

---

### Property 9: WashStatus Transition Validity

*For any* WashRecord in state S and any requested target state T, if the pair `(S, T)` is not in `{ (Pending, In-Progress), (Pending, Cancelled), (In-Progress, Completed), (In-Progress, Cancelled) }`, then the API must return HTTP 409. For any valid transition, the API must succeed and set the appropriate timestamp field (`startTime` for `In-Progress`, `endTime` for `Completed`, `cancelledAt` for `Cancelled`).

**Validates: Requirements 6.1, 6.2, 6.3, 6.4**

---

### Property 10: WashRecord Soft-Delete Invariant

*For any* WashRecord that has been cancelled, the record must remain retrievable via the API with `status = 'Cancelled'`. No API endpoint may permanently delete a WashRecord.

**Validates: Requirements 6.6**

---

### Property 11: Image Checksum Round-Trip

*For any* image with bytes B and SHA-256 checksum C = SHA256(B), an upload request that includes C must succeed and the created ImageRecord must store C. An upload request that includes any checksum C' ≠ C must be rejected with HTTP 422 (`code: IMAGE_CHECKSUM_MISMATCH`).

**Validates: Requirements 9.2, 9.3**

---

### Property 12: ImageRecord Completeness and Retention

*For any* successfully uploaded image, the created ImageRecord must contain non-null values for all ten required fields (`imageId`, `washId`, `customerId`, `outletId`, `timestamp`, `capturedBy`, `deviceId`, `checksum`, `processingStatus`, `retentionExpiry`), and `retentionExpiry` must be at least 90 days after `createdAt`.

**Validates: Requirements 9.5, 9.6**

---

### Property 13: Damage-Evidence Retention Protection

*For any* ImageRecord with `imageCategory = 'damage-evidence'` whose `retentionExpiry` is in the future, a permanent deletion request must be rejected with HTTP 403 and an AuditLog entry of type `IMAGE_DELETED` must be created recording the rejection.

**Validates: Requirements 12.5**

---

### Property 14: AuditLog Immutability and Completeness

*For any* critical action in the set `{ USER_LOGIN, USER_LOGIN_FAILED, USER_LOGOUT, ROLE_GRANTED, ROLE_REVOKED, WASH_CANCELLED, IMAGE_DELETED, IMAGE_ARCHIVED, CUSTOMER_EXPORTED, CUSTOMER_DELETED, RETENTION_POLICY_MODIFIED, OUTLET_OWNERSHIP_CHANGED, PRICING_RULE_CREATED, PRICING_RULE_UPDATED, PRICING_RULE_DELETED, NOTIFICATION_FAILED }`, exactly one AuditLog entry must be created containing non-null values for `auditId`, `userId`, `tenantId`, `organizationId`, `outletId`, `actionType`, `resourceId`, `timestamp`, and `ipAddress`. No existing AuditLog entry may be modified or deleted through any API endpoint.

**Validates: Requirements 13.1, 13.2, 13.3**

---

### Property 15: AuditLog Filter Correctness

*For any* AuditLog query with filters `(outletId, actionType, dateRange)`, every entry in the response must satisfy all supplied filter predicates, and no entry satisfying all predicates must be absent from the response (within the same page).

**Validates: Requirements 13.4**

---

### Property 16: Revenue Aggregation Correctness

*For any* set of WashRecords with `status = 'Completed'` within a given date range and `outletId`, the revenue summary returned by the reporting endpoint must equal the arithmetic sum of `amountPaid` grouped by `paymentMethod`, and the service type counts must equal the count of records grouped by `serviceType`. No records from a different `outletId` may appear in the aggregation.

**Validates: Requirements 14.1, 14.6**

---

### Property 17: Pricing Rule Resolution

*For any* vehicle entry request specifying `vehicleCategory` C and `serviceType` S, if the outlet has a configured `PricingRule` for `(C, S)`, the WashRecord's `price` must equal that rule's `price`. If no rule exists for `(C, S)`, the API must return HTTP 422 (`code: PRICING_RULE_NOT_FOUND`).

**Validates: Requirements 17.3, 17.4**

---

### Property 18: API Response Envelope Invariants

*For any* list endpoint response, the JSON body must contain the fields `data` (array), `page` (positive integer), `pageSize` (positive integer ≤ 200), `totalCount` (non-negative integer), and `totalPages` (non-negative integer). *For any* API response, the `X-Request-Id` header must be present and contain a non-empty string. *For any* request with an invalid payload, the HTTP 422 response body must contain `code` (string), `message` (string), and `fields` (non-empty array).

**Validates: Requirements 16.2, 16.3, 16.5**

---

### Property 19: Log Sanitization

*For any* structured log entry emitted by the API or AIService, the entry must not contain any of the following: JWT secret values, raw auth tokens, customer name or phone number, raw image storage URLs, or payment card information. The entry must contain `X-Request-Id` (for API logs) or `processingId` (for AI job logs).

**Validates: Requirements 18.1, 18.2, 18.3**

---

### Property 20: Customer Anonymisation Completeness

*For any* customer deletion request, after the operation completes, the Customer record's `name` and `phone` fields must be replaced with placeholder values (e.g., `"[ANONYMISED]"` and `"0000000000"`), `isAnonymised` must be `true`, and an AuditLog entry of type `CUSTOMER_DELETED` must exist recording the acting user and the `customerId`.

**Validates: Requirements 19.3, 19.5**

---

### Property 21: Upload Deduplication

*For any* image with SHA-256 checksum C, if an upload with checksum C has already been successfully completed for the same `washId`, a subsequent upload request with the same checksum and `washId` must not create a duplicate ImageRecord; the API must return the existing `imageId`.

**Validates: Requirements 15.5**

---

### Property 22: Kiosk PIN gate

*For any* request to `POST /api/v1/auth/kiosk` where `accessPin` does not equal the configured kiosk PIN, THE API MUST return HTTP 401 and MUST NOT issue JWT or refresh artefacts. *For any* request where `accessPin` matches the configured kiosk PIN AND a designated kiosk user exists and is active, THE API MUST return HTTP 200 with JWT/`refreshToken` artefacts indistinguishable in shape from the `/api/v1/auth/login` success payload and MUST audit success or failure appropriately.

**Validates: Requirements 20.1–20.6**

---

## Testing Strategy

### Dual Testing Approach

Every module uses both example-based tests and property-based tests:

- **Unit tests** cover specific examples, integration points between layers, and error conditions.
- **Property tests** cover universal invariants across randomised inputs (minimum 100 iterations per property).

### Property Test Configuration

**Framework:** `fast-check` (TypeScript)

Each property test is tagged:
```
Feature: car-wash-management-platform, Property N: <property_text>
```

**Generators to implement:**
- `arbTenantContext` — random `{ tenantId, organizationId, outletId }`
- `arbUser(role?)` — random User with optional fixed role
- `arbWashRecord(status?)` — random WashRecord with optional fixed status
- `arbImageRecord(category?)` — random ImageRecord with optional fixed category
- `arbPlateNumber` — strings matching and not matching the plate regex
- `arbPhoneNumber` — strings of exactly 10 digits and strings that don't conform
- `arbPricingRule` — random `(VehicleCategory, ServiceType, price)` triple
- `arbAuditAction` — random AuditActionType

**Minimum iterations:** 100 per property test run.

### Unit Test Focus Areas

- `WashService.transitionStatus` — all 16 `(from, to)` pairs
- `PricingService.resolvePrice` — lookup hit and miss
- `ImageService.verifyChecksum` — matching and mismatched checksums
- `AuthService.issueJwt` — expiry claim, claims content
- `RetentionService.processExpired` — cold storage call, audit log creation
- `TenantIsolationMiddleware` — matching and mismatched tenant/outlet contexts
- `RoleGuard` — all role pairs against all endpoint requirements
- `SyncWorker` (mobile) — FIFO ordering, deduplication, conflict detection

### Integration Test Focus Areas

- Full wash lifecycle: entry → in-progress → completed with payment
- Image upload pipeline: capture → checksum → upload → AI job enqueue
- Offline sync: queue operations offline → restore connectivity → verify sync order
- Retention scheduler: create expired ImageRecords → run scheduler → verify cold storage calls
- SSE stream: status change → verify event received within 3 seconds
- PlateRecognizer proxy: verify token not present in client response
- PDF export: verify output contains required fields and correct outlet data only

### Storage Adapter Tests

`MemoryStorageProvider` backs property and integration tests. Production behavior is exercised via `S3StorageProvider` against real or LocalStack-compatible endpoints in dedicated environments.

### Permission Tests

A matrix test verifies every `(role, endpoint)` combination returns the correct HTTP status (200/403) for all 7 roles × all defined endpoints.
