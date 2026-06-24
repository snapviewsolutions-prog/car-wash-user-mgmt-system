# Implementation Plan: Car Wash Management Platform

## Overview

Implement the Car Wash Management Platform as a TypeScript monorepo with four packages: `packages/api` (Node.js/Express), `packages/mobile` (React Native/Expo), `packages/web` (React/Vite), and `packages/ai-service` (async Bull worker). A shared types package ties them together. Tasks are ordered to build foundational infrastructure first, then domain logic, then clients, then cross-cutting concerns.

### MVP / Firebase-demo parity (shipped incrementally)

The following behaviours are wired in repository code (`packages/api`, `packages/web`, `packages/mobile`). Use this checklist with **Requirements 5–8, 7.5–7.6, 14.2–14.6, 17.6, 20, 21** in `.kiro`.

- [x] Development seed routine after env validation (`seedDevData`) — _Requirements 21_
- [x] Shared kiosk PIN auth `POST /api/v1/auth/kiosk`, env-driven agent resolution — _Requirement 20_
- [x] `GET /api/v1/customers/lookup?plateNumber=` — _Requirement 5_
- [x] `GET /api/v1/pricing/rules` listing for authenticated outlet staff — _Requirement 17_
- [x] Wash create optional `deliveryDeadlineTime`, `PATCH /api/v1/washes/:washId` remarks, remarks on lifecycle transition body, `POST .../notify` — _Requirements 5–8_
- [x] Queue rows enrich with `customerPhone` when meaningful — _Requirement 7.6_
- [x] SSE `GET /api/v1/washes/stream` JWT via Bearer or `?access_token=` — _Requirement 7.5_
- [x] Web Vite SPA (`packages/web`) calling API with proxy/auth patterns
- [x] Mobile single-module demo flows (offline queue parity partial vs full layered app in tasks below)

Remainder of this tasks file still captures the **target** layering (folders, exhaustive tests, AIService isolation). Larger integration / permission-matrix work is not fully exercised yet.

---

## Tasks

- [x] 1. Monorepo scaffold and shared types package
  - Initialise the root `package.json` with workspaces pointing to `packages/*`
  - Create `packages/shared/` with `tsconfig.json` and `index.ts` exporting all domain interfaces: `BaseEntity`, `User`, `Role`, `ROLE_HIERARCHY`, `Customer`, `Vehicle`, `WashRecord`, `WashStatus`, `VALID_TRANSITIONS`, `ImageRecord`, `ImageCategory`, `AuditLog`, `AuditActionType`, `PricingRule`, `SyncQueueEntry`, `StorageProvider`, `UploadParams`, `StorageFile`, `PaginatedResponse`, `ErrorResponse`
  - Add `VehicleCategory`, `ServiceType`, `PaymentMethod`, `ConsentFlags` types
  - Configure path aliases so all packages import from `@carwash/shared`
  - _Requirements: 1.1, 4.2, 16.2_

- [ ] 2. API package scaffold and environment validation
  - Scaffold `packages/api/` with Express 5, TypeScript 5, `ts-node-dev`, `zod`, `bcrypt`, `jsonwebtoken`, `@aws-sdk/client-s3`, `bull`, `ioredis`
  - Implement `src/config/env.ts`: read and validate required env vars (`JWT_SECRET`, `JWT_REFRESH_SECRET`, `PLATERECOGNIZER_TOKEN`, `HUGGINGFACE_API_KEY`, `MESSAGING_API_KEY`, `REDIS_URL`, and when `NODE_ENV` ≠ `test`: `AWS_REGION`, `AWS_S3_BUCKET`); exit with descriptive error if any are absent
  - Wire `src/app.ts` and `src/server.ts` with Express app factory
  - _Requirements: 4.1, 4.4, 4.5_

  - [-] 2.1 Write property test for env validation
    - **Property: Any startup with a missing required env var must exit before accepting connections**
    - **Validates: Requirements 4.4**

- [ ] 3. Core API middleware
  - [-] 3.1 Implement `requestIdMiddleware` — attach UUID v4 as `X-Request-Id` on every request/response
    - _Requirements: 16.5_
  - [-] 3.2 Implement `authGuard` — validate JWT signature and expiry, attach `AuthContext` (`userId`, `tenantId`, `organizationId`, `outletId`, `role`) to `req`; return 401 on invalid/expired token; check refresh token revocation list in Firestore
    - _Requirements: 2.1, 2.3, 2.5_
  - [-] 3.3 Implement `tenantIsolationMiddleware` — compare resource `tenantId`/`outletId` against `AuthContext`; return 403 with `ISOLATION_VIOLATION` for mismatches; allow `REGIONAL_MANAGER` org-wide and `SUPER_ADMIN` global access
    - _Requirements: 1.2, 1.3, 1.4, 1.5, 1.6_
  - [-] 3.4 Implement `roleGuard` factory — accept minimum role, compare against `ROLE_HIERARCHY`, return 403 with `RBAC_INSUFFICIENT_ROLE` when insufficient
    - _Requirements: 3.1, 3.2, 3.3_
  - [-] 3.5 Implement `validationPipe` — validate request body/params against Zod schema; return 422 with `code`, `message`, `fields` array on failure
    - _Requirements: 16.3, 16.6_
  - [ ] 3.6 Implement `errorHandler` — map domain errors to HTTP responses; strip stack traces from 500 responses; include `X-Request-Id`
    - _Requirements: 16.4_

  - [~] 3.7 Write property test for tenant isolation middleware
    - **Property 2: Tenant and Outlet Isolation**
    - **Validates: Requirements 1.2, 1.3, 1.6**

  - [~] 3.8 Write property test for role guard
    - **Property 3: Role Hierarchy Enforcement**
    - **Validates: Requirements 3.1, 3.2, 3.3**

  - [~] 3.9 Write property test for validation pipe (plate and phone)
    - **Property 7: Input Validation — Plate and Phone**
    - **Validates: Requirements 5.3, 5.4**

  - [~] 3.10 Write property test for API response envelope
    - **Property 18: API Response Envelope Invariants**
    - **Validates: Requirements 16.2, 16.3, 16.5**

- [~] 4. Checkpoint — Core middleware
  - Ensure all middleware unit tests pass, ask the user if questions arise.

- [ ] 5. Authentication module
  - [~] 5.1 Implement `AuthService` — `loginWithPassword` (bcrypt verify, issue JWT + refresh token), `loginWithGoogle` (OAuth2 code exchange), `refreshToken` (validate refresh token, issue new JWT), `logout` (revoke refresh token in Firestore), `issueJwt` (exp = iat + 86400s)
    - _Requirements: 2.1, 2.2, 2.4, 2.5, 2.6_
  - [~] 5.2 Implement `AuthController` — wire `POST /api/v1/auth/login`, `POST /api/v1/auth/google`, `POST /api/v1/auth/refresh`, `POST /api/v1/auth/logout`; generate AuditLog entry for every login attempt
    - _Requirements: 2.7_
  - [~] 5.3 Implement `UserRepository` — Firestore CRUD for User documents; `findByEmail`, `findById`, `setRevoked`
    - _Requirements: 2.5, 2.6_

  - [~] 5.4 Write property test for JWT expiry invariant
    - **Property 4: JWT Expiry Invariant**
    - **Validates: Requirements 2.2**

  - [~] 5.5 Write property test for refresh token round-trip
    - **Property 5: Refresh Token Round-Trip**
    - **Validates: Requirements 2.4**

  - [~] 5.6 Write property test for login audit coverage
    - **Property 6: Login Audit Coverage**
    - **Validates: Requirements 2.7**

- [ ] 6. Audit module
  - [~] 6.1 Implement `AuditRepository` — append-only Firestore writes; `create(entry)` only, no update/delete methods; `query(filters)` with `outletId`, `actionType`, `dateRange` support
    - _Requirements: 13.2, 13.3_
  - [~] 6.2 Implement `AuditService` — `log(action)` helper used by all other services; `queryLogs(filters, pagination)` returning paginated results within 5s for 90-day windows
    - _Requirements: 13.1, 13.5_
  - [~] 6.3 Implement `AuditController` — wire `GET /api/v1/audit` with `READ_ONLY_AUDITOR` role guard, pagination, and filter query params
    - _Requirements: 13.4_

  - [~] 6.4 Write property test for AuditLog immutability and completeness
    - **Property 14: AuditLog Immutability and Completeness**
    - **Validates: Requirements 13.1, 13.2, 13.3**

  - [~] 6.5 Write property test for AuditLog filter correctness
    - **Property 15: AuditLog Filter Correctness**
    - **Validates: Requirements 13.4**

- [ ] 7. Customer and Vehicle module
  - [~] 7.1 Implement `CustomerRepository` and `VehicleRepository` — Firestore CRUD; `findByPlate(plate, outletId)`, `findById(customerId)`, `anonymise(customerId)`
    - _Requirements: 5.2, 19.3_
  - [~] 7.2 Implement `CustomerService` — `lookup(plate)` returning customer + last vehicle category; `exportData(customerId)` returning full JSON; `initiateAnonymisation(customerId)` replacing name/phone with placeholders and setting `isAnonymised = true`; `updateConsent(customerId, flags)`
    - _Requirements: 5.2, 19.1, 19.2, 19.3, 19.4_
  - [~] 7.3 Implement `CustomerController` — wire `GET /api/v1/customers/lookup`, `GET /api/v1/customers/:customerId`, `POST /api/v1/customers/:customerId/export`, `DELETE /api/v1/customers/:customerId`, `PATCH /api/v1/customers/:customerId/consent` with appropriate role guards
    - _Requirements: 19.1, 19.2, 19.5_

  - [~] 7.4 Write property test for customer anonymisation completeness
    - **Property 20: Customer Anonymisation Completeness**
    - **Validates: Requirements 19.3, 19.5**

- [ ] 8. Outlet and Pricing module
  - [~] 8.1 Implement `OutletRepository` and `PricingRepository` — Firestore CRUD; `findPricingRule(outletId, vehicleCategory, serviceType)`
    - _Requirements: 17.1_
  - [~] 8.2 Implement `PricingService` — `resolvePrice(outletId, vehicleCategory, serviceType)` returning price or throwing `PRICING_RULE_NOT_FOUND`; `createRule`, `updateRule`, `deleteRule` each generating AuditLog entries with previous and new values
    - _Requirements: 17.3, 17.4, 17.5_
  - [~] 8.3 Implement `OutletController` and `PricingController` — wire all outlet and pricing endpoints with `OUTLET_MANAGER` / `ORG_ADMIN` role guards
    - _Requirements: 3.4, 17.2_

  - [~] 8.4 Write property test for pricing rule resolution
    - **Property 17: Pricing Rule Resolution**
    - **Validates: Requirements 17.3, 17.4**

- [ ] 9. Wash lifecycle module
  - [~] 9.1 Implement `WashRepository` — Firestore CRUD; `findQueue(outletId, pagination)` returning `Pending` + `In-Progress` records ordered by deadline ascending; `findById(washId)`
    - _Requirements: 7.1, 7.4_
  - [~] 9.2 Implement `WashService` — `createWash(payload, authContext)` setting `status = Pending`, resolving price via `PricingService`, recording `createdBy` and `createdAt`; `transitionStatus(washId, targetStatus, authContext)` enforcing `VALID_TRANSITIONS`, setting `startTime`/`endTime`/`cancelledAt`, generating AuditLog on cancellation; `getQueue(outletId, pagination)` with `deadlineWarning` flag injection
    - _Requirements: 5.1, 5.7, 5.8, 6.1, 6.2, 6.3, 6.4, 6.5, 6.6, 7.3_
  - [~] 9.3 Implement `WashController` — wire `POST /api/v1/washes`, `GET /api/v1/washes`, `GET /api/v1/washes/:washId`, `PATCH /api/v1/washes/:washId/status`, `POST /api/v1/washes/:washId/notify`
    - _Requirements: 7.1, 8.1, 8.2_

  - [~] 9.4 Write property test for WashRecord creation invariants
    - **Property 8: WashRecord Creation Invariants**
    - **Validates: Requirements 5.1, 5.7, 5.8**

  - [~] 9.5 Write property test for WashStatus transition validity
    - **Property 9: WashStatus Transition Validity**
    - **Validates: Requirements 6.1, 6.2, 6.3, 6.4**

  - [~] 9.6 Write property test for WashRecord soft-delete invariant
    - **Property 10: WashRecord Soft-Delete Invariant**
    - **Validates: Requirements 6.6**

  - [~] 9.7 Write property test for entity metadata completeness
    - **Property 1: Entity Metadata Completeness**
    - **Validates: Requirements 1.1**

- [~] 10. Checkpoint — Core domain services
  - Ensure all unit and property tests for auth, audit, customer, outlet, pricing, and wash modules pass. Ask the user if questions arise.

- [ ] 11. StorageProvider abstraction and Amazon S3 implementation
  - [~] 11.1 Implement `StorageProvider` interface in `packages/api/src/adapters/storage/StorageProvider.ts` with methods `uploadFile`, `deleteFile`, `generateSignedUrl`, `archiveFile`, `moveToColdStorage`
    - _Requirements: 10.1_
  - [~] 11.2 Implement `S3StorageProvider` — use `@aws-sdk/client-s3`; bucket/region via env vars; IAM default credential chain in AWS; optional `AWS_ENDPOINT_URL` for local compatibility
    - _Requirements: 10.2, 10.3, 10.5_
  - [~] 11.3 Implement factory in `adapters/storage/index.ts` — production uses `S3StorageProvider`; `NODE_ENV=test` uses in-memory adapter for suites that do not need AWS
    - _Requirements: 10.4_
  - [~] 11.4 Property/integration coverage for uploads and deletes via `MemoryStorageProvider` in test; optionally add formal contract suite shared by both implementations
    - _Requirements: 10.1, 10.2_

- [ ] 12. Image upload pipeline
  - [~] 12.1 Implement `ImageRepository` — Firestore CRUD; `findByWashId(washId)`, `findByChecksum(checksum, washId)` for deduplication, `softDelete(imageId, userId)`, `updateAiResult(imageId, aiFields)`
    - _Requirements: 9.5, 12.4, 21_
  - [~] 12.2 Implement `ImageService` — `uploadImage(file, metadata, authContext)`: verify SHA-256 checksum, check deduplication via `findByChecksum`, store via `StorageProvider.uploadFile`, create `ImageRecord` with `retentionExpiry = createdAt + 90 days`, enqueue AI job; `softDeleteImage(imageId, authContext)`: enforce damage-evidence retention protection, generate AuditLog; `getAiResult(imageId)`
    - _Requirements: 9.2, 9.3, 9.4, 9.5, 9.6, 11.2, 12.4, 12.5, 12.6_
  - [~] 12.3 Implement `ImageController` — wire `POST /api/v1/images/upload`, `GET /api/v1/images/:imageId`, `GET /api/v1/images/:imageId/ai`, `DELETE /api/v1/images/:imageId`
    - _Requirements: 11.6_

  - [~] 12.4 Write property test for image checksum round-trip
    - **Property 11: Image Checksum Round-Trip**
    - **Validates: Requirements 9.2, 9.3**

  - [~] 12.5 Write property test for ImageRecord completeness and retention
    - **Property 12: ImageRecord Completeness and Retention**
    - **Validates: Requirements 9.5, 9.6**

  - [~] 12.6 Write property test for damage-evidence retention protection
    - **Property 13: Damage-Evidence Retention Protection**
    - **Validates: Requirements 12.5**

  - [~] 12.7 Write property test for upload deduplication
    - **Property 21: Upload Deduplication**
    - **Validates: Requirements 15.5**

- [ ] 13. Plate recognition proxy
  - [~] 13.1 Implement `PlateRecognizerAdapter` — forward image to PlateRecognizer API using `PLATERECOGNIZER_TOKEN` from env; return recognised plate and vehicle type; never expose token in response or logs
    - _Requirements: 5.5, 5.6_
  - [~] 13.2 Wire `POST /api/v1/plate/recognize` in a `PlateController` with `SERVICE_AGENT` role guard
    - _Requirements: 5.5, 5.6_

- [ ] 14. Notification service
  - [~] 14.1 Implement `MessagingAdapter` — dispatch WhatsApp notification via configured provider using `MESSAGING_API_KEY` from env; return success/failure outcome
    - _Requirements: 8.2_
  - [~] 14.2 Implement `NotificationService` — `sendReadyNotification(washId, authContext)`: validate WashStatus is `In-Progress` or `Completed`, construct message with plate + outlet name, call `MessagingAdapter`, record `notificationSentAt` and `notificationOutcome` on WashRecord, generate AuditLog on failure
    - _Requirements: 8.1, 8.3, 8.4_

- [ ] 15. Retention scheduler
  - [~] 15.1 Implement `RetentionService` — `processExpired()`: query ImageRecords where `retentionExpiry <= now AND isDeleted = false`, call `StorageProvider.moveToColdStorage` for each, update `ImageRecord.isDeleted = true`, generate AuditLog entry of type `IMAGE_ARCHIVED`
    - _Requirements: 12.2, 12.3, 12.6_
  - [~] 15.2 Implement `RetentionScheduler` — cron job running every 24 hours calling `RetentionService.processExpired()`; emit structured log on each run
    - _Requirements: 12.3_

- [ ] 16. Real-time queue (SSE)
  - [~] 16.1 Implement SSE endpoint `GET /api/v1/washes/stream` — scope stream to authenticated user's `outletId`; push updated WashRecord JSON within 3 seconds of any status change for that outlet; handle client disconnection gracefully
    - _Requirements: 7.2_

- [ ] 17. Reporting module
  - [~] 17.1 Implement `ReportService` — `getRevenueSummary(outletId, dateRange)`: aggregate `amountPaid` by `paymentMethod` and count by `serviceType` from `Completed` WashRecords; enforce outlet isolation; `getTransactions(outletId, dateRange, pagination)`: paginated completed washes ordered by `endTime` desc; `generatePdf(outletId, dateRange)`: produce PDF with outlet name, date range, revenue summary, transaction table
    - _Requirements: 14.1, 14.3, 14.4, 14.6_
  - [~] 17.2 Implement `ReportController` — wire `GET /api/v1/reports/revenue` (`SUPERVISOR+`), `GET /api/v1/reports/transactions` (`SUPERVISOR+`), `GET /api/v1/reports/transactions/pdf` (`OUTLET_MANAGER+`)
    - _Requirements: 14.2, 14.5_

  - [~] 17.3 Write property test for revenue aggregation correctness
    - **Property 16: Revenue Aggregation Correctness**
    - **Validates: Requirements 14.1, 14.6**

- [ ] 18. User and role management endpoints
  - [~] 18.1 Implement `UserService` — `listUsers(orgId, pagination)`, `grantRole(targetUserId, role, actingUser)`, `revokeRole(targetUserId, role, actingUser)`; generate AuditLog entries for grant/revoke
    - _Requirements: 3.5, 3.7_
  - [~] 18.2 Implement `UserController` — wire `GET /api/v1/users` (`ORG_ADMIN+`), `POST /api/v1/users/:userId/roles` (`ORG_ADMIN+`), `DELETE /api/v1/users/:userId/roles/:role` (`ORG_ADMIN+`)
    - _Requirements: 3.5, 3.6_

- [ ] 19. Health check and observability
  - [~] 19.1 Implement `GET /api/v1/health` — return 200 JSON with status of API, Firestore connection, StorageProvider connection, and AI job queue depth; no auth required
    - _Requirements: 18.5_
  - [~] 19.2 Implement structured JSON request logger middleware — emit `X-Request-Id`, method, path, status, response time; sanitise to exclude JWT secrets, PII, raw image URLs, payment info
    - _Requirements: 18.1, 18.2_
  - [~] 19.3 Implement alerting hook — on critical failure (unhandled exception, queue worker crash), emit alert through configured alerting channel within 60 seconds
    - _Requirements: 18.4_

  - [~] 19.4 Write property test for log sanitization
    - **Property 19: Log Sanitization**
    - **Validates: Requirements 18.1, 18.2, 18.3**

- [~] 20. Checkpoint — Full API
  - Ensure all API unit, property, and integration tests pass. Run the permission matrix test (7 roles × all endpoints). Ask the user if questions arise.

- [ ] 21. AI service package
  - [~] 21.1 Scaffold `packages/ai-service/` with Bull, `ioredis`, HuggingFace Inference SDK, TypeScript; implement env validation for `HUGGINGFACE_API_KEY`, `HUGGINGFACE_MODEL_ID`, `REDIS_URL`, `FIREBASE_SERVICE_ACCOUNT`
    - _Requirements: 11.1, 11.5_
  - [~] 21.2 Implement `HuggingFaceAdapter` — `analyze(imageBuffer, imageCategory)` calling HuggingFace inference using `HUGGINGFACE_MODEL_ID` from env; return `{ modelVersion, confidenceScore, processingId }`; model selection is a config change only
    - _Requirements: 11.5_
  - [~] 21.3 Implement `ImageAnalysisWorker` — Bull worker consuming `ai-processing` queue; call `HuggingFaceAdapter.analyze()`; on success update `ImageRecord` with AI result fields; on failure retry up to 3 times with exponential back-off (1s, 2s, 4s); mark job `failed` after exhaustion
    - _Requirements: 11.3, 11.4_
  - [~] 21.4 Implement `AIQueueAdapter` in `packages/api` — `enqueueJob({ imageId, washId, imageCategory, storageUri })` publishing to Bull queue `ai-processing`
    - _Requirements: 11.2_
  - [~] 21.5 Emit structured log entries for every job event (enqueued, started, completed, failed) including `processingId`, `imageId`, elapsed time
    - _Requirements: 18.3_

  - [~] 21.6 Write unit tests for AIService retry policy
    - Test exponential back-off timing and max-retry exhaustion
    - _Requirements: 11.3_

- [ ] 22. Mobile app package scaffold and auth
  - [~] 22.1 Scaffold `packages/mobile/` with Expo SDK 51, TypeScript, React Query, Zustand, Expo SecureStore, Expo Camera, `@react-native-community/netinfo`
    - _Requirements: 15.1_
  - [~] 22.2 Implement `SecureTokenStore` — store/retrieve/clear JWT and refresh token using `expo-secure-store`; never write tokens to AsyncStorage or logs
    - _Requirements: 2.8_
  - [~] 22.3 Implement `GoogleSignIn` flow and typed API client (`services/api/`) — attach JWT to every request, handle 401 by triggering token refresh, handle 403 gracefully
    - _Requirements: 2.1, 2.4_
  - [~] 22.4 Implement `LoginScreen` and auth Zustand slice
    - _Requirements: 2.1_

- [ ] 23. Mobile offline sync engine
  - [~] 23.1 Implement `SyncQueue` — persist `SyncQueueEntry` records to AsyncStorage; `enqueue(entry)`, `dequeue()`, `markCompleted(localId)`, `markFailed(localId)`, `findByChecksum(checksum, washId)` for deduplication
    - _Requirements: 9.7, 15.1, 15.5_
  - [~] 23.2 Implement `SyncWorker` — monitor connectivity via `NetInfo`; drain queue in FIFO order when online; retry failed entries up to 3 times; mark `failed` after exhaustion and surface error indicator; verify server-returned checksum matches local checksum after image upload
    - _Requirements: 9.8, 9.9, 15.2, 15.6_
  - [~] 23.3 Implement `ConflictResolver` — detect server-state vs local-queued-state conflicts; surface `ConflictModal` to user showing both states; require user resolution before proceeding
    - _Requirements: 15.4_
  - [~] 23.4 Implement `ConnectivityBadge` component and `useConnectivity` hook — display online/offline status indicator
    - _Requirements: 15.3_
  - [~] 23.5 Implement sync progress indicator — show count of remaining SyncQueue operations while syncing
    - _Requirements: 15.6_

  - [~] 23.6 Write unit tests for SyncWorker
    - Test FIFO ordering, checksum deduplication, conflict detection, and retry exhaustion
    - _Requirements: 15.2, 15.5_

- [ ] 24. Mobile camera and image capture
  - [~] 24.1 Implement `CameraService` — capture image via Expo Camera, compute SHA-256 checksum of image bytes, compress image, return `{ imageBuffer, checksum, mimeType }`
    - _Requirements: 9.1, 9.2_
  - [~] 24.2 Implement `ImageCaptureScreen` — support all four `ImageCategory` values; enqueue `UPLOAD_IMAGE` operation to `SyncQueue` with checksum; show capture confirmation
    - _Requirements: 9.1, 9.7_

- [ ] 25. Mobile wash workflow screens
  - [~] 25.1 Implement `EntryScreen` — licence plate input with regex validation, optional camera capture for plate recognition (proxied via API), customer lookup display, service type selection, wash creation (enqueued to SyncQueue offline)
    - _Requirements: 5.1, 5.2, 5.3, 5.5_
  - [~] 25.2 Implement `QueueScreen` — display live wash queue via SSE stream; show `deadlineWarning` indicator; support status transitions; show `SyncStatusBar`
    - _Requirements: 7.1, 7.2, 7.3_
  - [~] 25.3 Wire `RootNavigator` and `TabNavigator` connecting all screens
    - _Requirements: 15.1_

- [~] 26. Checkpoint — Mobile app
  - Ensure all mobile unit tests pass including SyncWorker and CameraService tests. Ask the user if questions arise.

- [ ] 27. Web admin UI package
  - [~] 27.1 Scaffold `packages/web/` with React 18, TypeScript, Vite, React Router v6, React Query, Tailwind CSS; implement typed API client with JWT attachment and token refresh
    - _Requirements: 2.4_
  - [~] 27.2 Implement `GoogleOAuthFlow` and `TokenRefresh` in `services/auth/`; store tokens in memory (not localStorage); implement auth context
    - _Requirements: 2.1, 2.8_
  - [~] 27.3 Implement `DashboardPage` — outlet selector, live queue summary via React Query polling or SSE
    - _Requirements: 7.1, 7.2_
  - [~] 27.4 Implement `OutletsPage` — list outlets, create/edit outlet, manage pricing rules per outlet (role-gated UI for `OUTLET_MANAGER+`)
    - _Requirements: 17.1, 17.2_
  - [~] 27.5 Implement `UsersPage` — list users, grant/revoke roles (role-gated UI for `ORG_ADMIN+`)
    - _Requirements: 3.5_
  - [~] 27.6 Implement `ReportsPage` — date range picker, revenue summary chart, paginated transaction table, PDF export button (role-gated for `OUTLET_MANAGER+`)
    - _Requirements: 14.1, 14.3, 14.4_
  - [~] 27.7 Implement `AuditPage` — paginated audit log with `outletId`, action type, and date range filters (role-gated for `READ_ONLY_AUDITOR+`)
    - _Requirements: 13.4_

- [ ] 28. Integration wiring and end-to-end validation
  - [~] 28.1 Write integration test: full wash lifecycle — vehicle entry → in-progress → completed with payment; verify WashRecord fields, AuditLog entries, and pricing resolution
    - _Requirements: 5.1, 6.1, 6.3, 6.4, 17.3_
  - [~] 28.2 Write integration test: image upload pipeline — capture → checksum → upload → AI job enqueue → AI result update
    - _Requirements: 9.2, 9.3, 9.5, 11.2, 11.4_
  - [~] 28.3 Write integration test: offline sync — queue operations offline → restore connectivity → verify sync order and deduplication
    - _Requirements: 15.1, 15.2, 15.5_
  - [~] 28.4 Write integration test: retention scheduler — create expired ImageRecords → run scheduler → verify `moveToColdStorage` calls and AuditLog entries
    - _Requirements: 12.2, 12.3, 12.6_
  - [~] 28.5 Write integration test: SSE stream — status change → verify event received within 3 seconds
    - _Requirements: 7.2_
  - [~] 28.6 Write integration test: PlateRecognizer proxy — verify `PLATERECOGNIZER_TOKEN` is absent from client response and logs
    - _Requirements: 5.6_
  - [~] 28.7 Write integration test: PDF export — verify output contains outlet name, date range, revenue summary, and correct outlet data only
    - _Requirements: 14.4, 14.6_
  - [~] 28.8 Write permission matrix test — verify every `(role, endpoint)` combination returns correct HTTP status (200/403) for all 7 roles × all defined endpoints
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.8_

- [~] 29. Final checkpoint — All tests pass
  - Ensure all unit, property, integration, and permission matrix tests pass across all packages. Ask the user if questions arise.

---

## Notes

- Tasks marked with `*` are optional and can be skipped for a faster MVP
- Each task references specific requirements for traceability
- Checkpoints ensure incremental validation at key milestones
- Property tests use `fast-check` with minimum 100 iterations per property; tag each test with `Feature: car-wash-management-platform, Property N: <property_text>`
- Implement `fast-check` arbitraries (`arbTenantContext`, `arbUser`, `arbWashRecord`, `arbImageRecord`, `arbPlateNumber`, `arbPhoneNumber`, `arbPricingRule`, `arbAuditAction`) in a shared `test/property/arbitraries.ts` file before writing property tests
- The `StorageProviderContractTests` suite must be reusable for any future storage backend implementation
- No hardcoded credentials, folder IDs, or storage paths anywhere in source code
- All secrets read from environment variables; startup fails fast with descriptive error if any are missing

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1"] },
    { "id": 1, "tasks": ["2.1", "3.1", "3.2", "3.3", "3.4", "3.5", "3.6"] },
    { "id": 2, "tasks": ["5.1", "5.2", "5.3", "6.1", "6.2", "6.3", "8.1", "8.2", "8.3", "9.1", "11.1", "11.2", "11.3", "21.1"] },
    { "id": 3, "tasks": ["3.7", "3.8", "3.9", "3.10", "5.4", "5.5", "5.6", "6.4", "6.5", "7.1", "7.2", "7.3", "8.4", "9.2", "9.3", "11.4", "12.1", "13.1", "13.2", "14.1", "14.2", "15.1", "15.2", "17.1", "17.2", "18.1", "18.2", "19.1", "19.2", "19.3", "21.2", "21.3", "21.4", "21.5"] },
    { "id": 4, "tasks": ["7.4", "8.4", "9.4", "9.5", "9.6", "9.7", "12.2", "12.3", "16.1", "17.3", "18.3", "19.4", "21.6"] },
    { "id": 5, "tasks": ["12.4", "12.5", "12.6", "12.7", "22.1", "22.2", "22.3", "22.4"] },
    { "id": 6, "tasks": ["23.1", "23.2", "23.3", "23.4", "23.5", "24.1", "24.2", "27.1", "27.2"] },
    { "id": 7, "tasks": ["23.6", "25.1", "25.2", "25.3", "27.3", "27.4", "27.5", "27.6", "27.7"] },
    { "id": 8, "tasks": ["28.1", "28.2", "28.3", "28.4", "28.5", "28.6", "28.7", "28.8"] }
  ]
}
```
