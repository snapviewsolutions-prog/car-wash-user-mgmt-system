# Requirements Document

## Introduction

The Car Wash Management Platform is a multi-outlet, multi-tenant system for managing vehicle wash operations across one or more car wash outlets. It replaces a single-outlet React + Capacitor + Firebase demo with a production-grade platform consisting of:

- A **Node.js REST API backend** with clean layered architecture (UI → Domain → Service → Data Access → Storage → AI)
- A **React Native (Expo) mobile application** for service personnel, supporting offline-first operation, native camera, and deferred upload
- A **React web admin UI** for outlet and organisation management
- A **Google Drive–backed storage layer** behind a `StorageProvider` abstraction interface
- An **async AI image-processing service** powered by HuggingFace

All data flows through versioned REST APIs (`/api/v1/`). No client component accesses storage or the database directly. Every entity carries `tenantId`, `organizationId`, `outletId`, `createdBy`, `createdAt`, and `updatedAt` fields. Hardcoded credentials, API keys, and storage paths are forbidden.

---

## Glossary

- **Platform**: The Car Wash Management Platform as a whole, comprising the API, mobile app, web admin UI, storage layer, and AI service.
- **API**: The versioned Node.js REST backend, reachable at `/api/v1/`.
- **Mobile App**: The React Native (Expo) application used by service personnel at an outlet.
- **Web Admin UI**: The React web application used by managers and administrators.
- **Tenant**: The top-level billing and isolation boundary, identified by `tenantId`.
- **Organisation**: A business entity within a Tenant, identified by `organizationId`.
- **Outlet**: A single physical car wash location within an Organisation, identified by `outletId`.
- **User**: An authenticated human actor interacting with the Platform.
- **Role**: A named permission set assigned to a User. Valid roles are `SUPER_ADMIN`, `ORG_ADMIN`, `REGIONAL_MANAGER`, `OUTLET_MANAGER`, `SUPERVISOR`, `SERVICE_AGENT`, and `READ_ONLY_AUDITOR`.
- **WashRecord**: The entity representing a single vehicle wash event, containing lifecycle state, image references, payment data, and audit metadata.
- **WashStatus**: The lifecycle state of a WashRecord. Valid values are `Pending`, `In-Progress`, `Completed`, and `Cancelled`.
- **Customer**: An entity representing a vehicle owner, identified by `customerId`.
- **Vehicle**: An entity representing a registered vehicle, identified by `vehicleId` and linked to a Customer.
- **ImageRecord**: The metadata entity for a single uploaded image, including checksum, retention expiry, and processing status.
- **ImageCategory**: The classification of an image. Valid values are `onboarding`, `pre-wash`, `post-wash`, and `damage-evidence`.
- **StorageProvider**: The interface through which all file storage operations are performed, abstracting the underlying storage backend.
- **AIService**: The isolated async service that performs HuggingFace-based image analysis.
- **AuditLog**: An immutable record of a critical system action.
- **JWT**: JSON Web Token used for session authentication.
- **Kiosk terminal**: A shared device (browser or kiosk) where staff authenticate with a PIN instead of typing personal credentials each time.
- **PlateRecognizer**: The external licence-plate recognition API consumed by the API backend (not the client).
- **SyncQueue**: The local queue on the Mobile App that holds operations pending upload when the device is offline.
- **RetentionPolicy**: The rule governing how long an ImageRecord must be retained before archival or deletion.
- **SHA-256**: The hashing algorithm used to compute image checksums.

---

## Requirements

### Requirement 1 — Multi-Tenant Data Isolation

**User Story:** As an ORG_ADMIN, I want all data to be strictly isolated by tenant, organisation, and outlet, so that users at one outlet cannot access data belonging to another outlet.

#### Acceptance Criteria

1. THE API SHALL include `tenantId`, `organizationId`, `outletId`, `createdBy`, `createdAt`, and `updatedAt` fields on every persisted entity.
2. WHEN the API receives a request for any resource, THE API SHALL verify that the authenticated User's `tenantId` and `outletId` match the resource's `tenantId` and `outletId` before returning or modifying the resource.
3. IF the authenticated User's scope does not include the requested resource's `outletId`, THEN THE API SHALL return an HTTP 403 response with a structured error body.
4. WHERE a User holds the `REGIONAL_MANAGER` role, THE API SHALL permit read and write access to all Outlets within the User's assigned `organizationId`.
5. WHERE a User holds the `SUPER_ADMIN` role, THE API SHALL permit read and write access to all Tenants, Organisations, and Outlets.
6. THE API SHALL enforce data isolation checks server-side on every request, independent of any client-side filtering.

---

### Requirement 2 — Authentication and Session Management

**User Story:** As a User, I want to authenticate securely and receive a time-limited session token, so that my session cannot be hijacked or replayed indefinitely.

#### Acceptance Criteria

1. THE API SHALL authenticate Users via OAuth2 with Google Sign-In or username/password credentials, issuing a signed JWT upon successful authentication.
2. THE API SHALL set JWT expiry to no more than 24 hours from the time of issuance.
3. WHEN a JWT expires, THE API SHALL return an HTTP 401 response on any subsequent authenticated request.
4. THE API SHALL support JWT refresh tokens that allow the Mobile App and Web Admin UI to obtain a new JWT without re-entering credentials, provided the refresh token has not been revoked.
5. IF a User's session is revoked by an administrator, THEN THE API SHALL reject all subsequent requests bearing that User's JWT or refresh token with an HTTP 401 response.
6. THE API SHALL store all credentials using a one-way hashing algorithm with a per-record salt; raw passwords SHALL NOT be stored or logged.
7. THE API SHALL generate an AuditLog entry for every successful and failed login attempt, recording the User identifier, timestamp, IP address, and outcome.
8. THE Mobile App SHALL NOT store credentials in plaintext; session tokens SHALL be stored in the device's secure keychain or equivalent secure storage.

---

### Requirement 3 — Role-Based Access Control

**User Story:** As a SUPER_ADMIN, I want a hierarchical permission model, so that each role can only perform the actions appropriate to its level of authority.

#### Acceptance Criteria

1. THE API SHALL enforce the role hierarchy: `SUPER_ADMIN` > `ORG_ADMIN` > `REGIONAL_MANAGER` > `OUTLET_MANAGER` > `SUPERVISOR` > `SERVICE_AGENT` > `READ_ONLY_AUDITOR`.
2. THE API SHALL evaluate permissions server-side on every request; client-side role checks SHALL NOT substitute for server-side enforcement.
3. WHEN a User with the `SERVICE_AGENT` role attempts to access an endpoint reserved for `OUTLET_MANAGER` or above, THE API SHALL return an HTTP 403 response.
4. THE API SHALL require the `OUTLET_MANAGER` role or above to create, update, or delete outlet configuration records.
5. THE API SHALL require the `ORG_ADMIN` role or above to grant or revoke roles for Users within the Organisation.
6. THE API SHALL require the `SUPER_ADMIN` role to modify tenant-level configuration or retention policies.
7. THE API SHALL generate an AuditLog entry whenever a role is granted or revoked, recording the acting User, the affected User, the role, and the timestamp.
8. THE API SHALL permit `READ_ONLY_AUDITOR` users to retrieve AuditLog entries and WashRecord history without the ability to create or modify any resource.

---

### Requirement 4 — Secrets and Configuration Management

**User Story:** As a SUPER_ADMIN, I want all credentials and API keys to be managed outside the source code, so that secrets are never exposed in version control or application logs.

#### Acceptance Criteria

1. THE API SHALL read all credentials, API keys, and storage paths exclusively from environment variables or a secrets manager at runtime.
2. THE API SHALL NOT include any credential, API key, storage path, or Firebase configuration value in source code, build artefacts, or client-side bundles.
3. THE Mobile App SHALL NOT include any credential, API key, or storage path in its source code or compiled bundle.
4. IF the API starts without a required environment variable, THEN THE API SHALL terminate with a descriptive error message identifying the missing variable, without logging any partial secret values.
5. THE API SHALL NOT write credential values, JWT secrets, or raw tokens to any log output.
6. OPTIONAL runtime configuration used only for kiosk or local bootstrap (PIN string, kiosk target-user email aliases) MAY be supplied via documented environment variables; see Requirements 20–21.

---

### Requirement 5 — Vehicle Entry and Customer Lookup

**User Story:** As a SERVICE_AGENT, I want to register a vehicle for a wash by entering or scanning its licence plate, so that the customer's history and pricing are pre-filled automatically.

#### Acceptance Criteria

1. WHEN a SERVICE_AGENT submits a vehicle entry request to the API, THE API SHALL create a WashRecord with `WashStatus` set to `Pending` and associate it with the current `outletId`.
2. WHEN a licence plate is provided in a vehicle entry request, THE API SHALL query the Customer collection for an existing record matching that plate and return the Customer's name, phone number, and most recent vehicle category in the response.
3. THE API SHALL accept licence plate values matching the pattern `[A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}` and reject plates that do not match with an HTTP 422 response containing a structured error body.
4. THE API SHALL accept phone numbers consisting of exactly 10 decimal digits and reject non-conforming values with an HTTP 422 response.
5. WHEN a vehicle entry request includes a camera image for plate recognition, THE API SHALL forward the image to the PlateRecognizer service using credentials stored in environment variables, and SHALL return the recognised plate and vehicle type to the caller.
6. THE API SHALL NOT expose the PlateRecognizer API token to the Mobile App or Web Admin UI.
7. THE API SHALL calculate the wash price based on the vehicle category and service type using the pricing rules defined in the outlet's configuration, and SHALL return the calculated price in the vehicle entry response.
8. WHEN a WashRecord is created, THE API SHALL record `createdBy` as the authenticated User's identifier and `createdAt` as the server-side UTC timestamp.
9. THE API SHALL expose `GET /api/v1/customers/lookup?plateNumber=<plate>` authenticated for SERVICE_AGENT Users and above, scoped to the user's `outletId`, satisfying the lookup behaviour described in Acceptance Criterion 2.
10. WHEN a SERVICE_AGENT submits a wash creation payload that includes optional `deliveryDeadlineTime` formatted as HH:mm (24-hour), THE API SHALL use that clock time together with outlet policy when computing wash deadline fields.

---

### Requirement 6 — Wash Lifecycle Management

**User Story:** As a SERVICE_AGENT, I want to transition a WashRecord through its lifecycle states, so that the queue reflects the real-time status of every vehicle.

#### Acceptance Criteria

1. THE API SHALL permit WashStatus transitions only in the sequence: `Pending` → `In-Progress` → `Completed`, or `Pending` → `Cancelled`, or `In-Progress` → `Cancelled`.
2. IF a request attempts a WashStatus transition that is not permitted by the sequence above, THEN THE API SHALL return an HTTP 409 response with a structured error body describing the invalid transition.
3. WHEN a WashRecord transitions to `In-Progress`, THE API SHALL record the transition timestamp in the `startTime` field and update `updatedAt`.
4. WHEN a WashRecord transitions to `Completed`, THE API SHALL record the transition timestamp in the `endTime` field, persist the `paymentMethod` and `amountPaid` values from the request, and update `updatedAt`.
5. WHEN a WashRecord is cancelled, THE API SHALL set `WashStatus` to `Cancelled`, record the cancellation timestamp, and generate an AuditLog entry identifying the acting User.
6. THE API SHALL NOT permanently delete a WashRecord; cancelled records SHALL be retained with `WashStatus` set to `Cancelled`.
7. WHEN a WashRecord transitions to `Completed`, THE API SHALL accept `paymentMethod` values of `Cash` or `UPI` only, and SHALL reject other values with an HTTP 422 response.
8. THE API SHALL support `PATCH /api/v1/washes/:washId` to update free-text `remarks` on a WashRecord without changing its `WashStatus`.
9. WHEN a WashStatus transition request includes optional free-text `remarks`, THE API SHALL persist those remarks on the WashRecord with the transition.

---

### Requirement 7 — Live Queue

**User Story:** As a SERVICE_AGENT, I want to see a real-time list of all active WashRecords for my outlet, so that I can manage the queue without refreshing the page.

#### Acceptance Criteria

1. THE API SHALL provide a paginated endpoint that returns all WashRecords with `WashStatus` of `Pending` or `In-Progress` for the authenticated User's `outletId`, ordered by deadline ascending.
2. THE API SHALL support server-sent events or WebSocket push notifications so that the Mobile App and Web Admin UI receive WashRecord updates within 3 seconds of a status change without polling.
3. WHEN a WashRecord's deadline is within 15 minutes and its `WashStatus` is `Pending`, THE API SHALL include a `deadlineWarning` flag set to `true` in the WashRecord response payload.
4. THE API SHALL return paginated results with a default page size of 50 records and a maximum page size of 200 records.
5. THE server-sent-events (SSE) stream for the outlet queue SHALL accept the session JWT via the standard `Authorization: Bearer <token>` header or, alternatively, via query parameter `access_token`; clients SHOULD prefer the header transport because URLs containing tokens may leak through browser history and access logs.
6. WHEN returning queue payloads for active washes (`Pending` / `In-Progress`), THE API MAY include `customerPhone` for display and notification previews when the linked Customer exists, is not anonymised, carries a conforming ten-digit phone, and that phone is not a walk-in or placeholder sentinel used by intake flows.

---

### Requirement 8 — Customer Notification

**User Story:** As a SERVICE_AGENT, I want to send a WhatsApp notification to a customer when their vehicle is ready, so that the customer knows to collect the vehicle.

#### Acceptance Criteria

1. WHEN a SERVICE_AGENT requests a customer notification for a WashRecord with `WashStatus` of `In-Progress` or `Completed`, THE API SHALL construct a notification message containing the vehicle's licence plate and the outlet's name, and SHALL dispatch it via the configured messaging provider.
2. THE API SHALL NOT expose messaging provider credentials to the Mobile App; all notification dispatch SHALL occur server-side.
3. IF the messaging provider returns an error, THEN THE API SHALL return an HTTP 502 response with a structured error body and SHALL generate an AuditLog entry recording the failure.
4. THE API SHALL record the notification dispatch timestamp and outcome on the WashRecord.

---

### Requirement 9 — Image Capture Pipeline

**User Story:** As a SERVICE_AGENT, I want to capture and upload images at each stage of the wash process, so that there is a visual record for dispute resolution and quality assurance.

#### Acceptance Criteria

1. THE Mobile App SHALL support image capture for all four ImageCategories: `onboarding`, `pre-wash`, `post-wash`, and `damage-evidence`.
2. WHEN the Mobile App captures an image, THE Mobile App SHALL compute a SHA-256 checksum of the image bytes before upload and include the checksum in the upload request.
3. WHEN the API receives an image upload request, THE API SHALL verify that the received file's SHA-256 checksum matches the checksum provided in the request, and SHALL reject mismatched uploads with an HTTP 422 response.
4. THE API SHALL store all images through the StorageProvider interface and SHALL NOT write image data directly to any storage backend bypassing the interface.
5. WHEN an image is stored, THE API SHALL create an ImageRecord containing `imageId`, `washId`, `customerId`, `outletId`, `timestamp`, `capturedBy`, `deviceId`, `checksum`, `processingStatus`, and `retentionExpiry`.
6. THE API SHALL set `retentionExpiry` to a minimum of 90 days from the `timestamp` of the ImageRecord.
7. WHILE the Mobile App has no network connectivity, THE Mobile App SHALL queue image upload operations in the SyncQueue and SHALL resume uploads automatically when connectivity is restored.
8. WHEN a queued image upload completes, THE Mobile App SHALL verify the server-returned checksum matches the locally computed checksum before marking the SyncQueue entry as complete.
9. IF a queued upload fails after 3 consecutive retry attempts, THEN THE Mobile App SHALL mark the SyncQueue entry with status `failed` and SHALL surface a visible error indicator to the User.

---

### Requirement 10 — Storage Abstraction

**User Story:** As a SUPER_ADMIN, I want all file storage to go through an abstraction interface, so that the storage backend can be replaced without rewriting business logic.

#### Acceptance Criteria

1. THE API SHALL implement a `StorageProvider` interface exposing at minimum the operations `uploadFile`, `deleteFile`, `generateSignedUrl`, `archiveFile`, and `moveToColdStorage`.
2. THE API SHALL use Google Drive via a service account as the default `StorageProvider` implementation, with credentials supplied through environment variables.
3. THE API SHALL NOT reference Google Drive–specific APIs outside the `StorageProvider` implementation class.
4. WHERE an alternative storage backend is configured via environment variable, THE API SHALL load the corresponding `StorageProvider` implementation without requiring changes to business logic.
5. THE API SHALL NOT hardcode Google Drive folder IDs, bucket names, or storage paths in source code.

---

### Requirement 11 — AI Image Processing

**User Story:** As an OUTLET_MANAGER, I want uploaded images to be automatically analysed for vehicle condition and damage, so that pre-wash and post-wash states are objectively documented.

#### Acceptance Criteria

1. THE AIService SHALL operate as an isolated async service; THE Mobile App and Web Admin UI SHALL NOT invoke HuggingFace inference endpoints directly.
2. WHEN an image upload is confirmed by the API, THE API SHALL enqueue an AI processing job containing the `imageId`, `washId`, and `ImageCategory`.
3. THE AIService SHALL process queued jobs using a worker pool and SHALL retry failed jobs up to 3 times with exponential back-off before marking the job as `failed`.
4. WHEN the AIService completes processing an image, THE AIService SHALL update the ImageRecord with `modelVersion`, `processingTimestamp`, `confidenceScore`, and `processingId`.
5. THE AIService SHALL NOT tightly couple processing logic to a single model version; model selection SHALL be configurable via environment variable.
6. THE API SHALL expose an endpoint that returns the AI processing result for a given `imageId`, accessible to Users with `SUPERVISOR` role or above.

---

### Requirement 12 — Legal Image Retention and Archival

**User Story:** As an ORG_ADMIN, I want wash images to be retained for at least 3 months and then archived, so that the organisation can defend against damage disputes and insurance claims.

#### Acceptance Criteria

1. THE API SHALL retain all ImageRecords and their associated files for a minimum of 90 days from the `timestamp` field of the ImageRecord.
2. WHEN an ImageRecord's `retentionExpiry` date is reached, THE API SHALL move the image file to cold storage via the `StorageProvider.moveToColdStorage` operation rather than deleting it immediately.
3. THE API SHALL run a scheduled retention enforcement job at least once every 24 hours to identify and process ImageRecords whose `retentionExpiry` has been reached.
4. THE API SHALL support soft-delete for ImageRecords; permanent deletion SHALL require a separate explicit action by a User with `ORG_ADMIN` role or above.
5. IF a permanent deletion is requested for a `damage-evidence` ImageRecord within its retention period, THEN THE API SHALL reject the request with an HTTP 403 response and SHALL generate an AuditLog entry.
6. THE API SHALL generate an AuditLog entry for every archival and permanent deletion operation, recording the `imageId`, acting User, and timestamp.

---

### Requirement 13 — Audit Logging

**User Story:** As a READ_ONLY_AUDITOR, I want an immutable log of all critical system actions, so that I can trace any change back to the User who made it.

#### Acceptance Criteria

1. THE API SHALL generate an AuditLog entry for each of the following actions: User login, User logout, role grant, role revoke, WashRecord cancellation, image deletion, image archival, customer data export, retention policy modification, and outlet ownership change.
2. THE API SHALL store AuditLog entries in an append-only data store; existing AuditLog entries SHALL NOT be modified or deleted through any API endpoint.
3. THE API SHALL include in every AuditLog entry: a unique `auditId`, the acting User's `userId`, the `tenantId`, `organizationId`, `outletId`, the action type, the affected resource identifier, the UTC timestamp, and the request IP address.
4. THE API SHALL provide a paginated endpoint for retrieving AuditLog entries, accessible to Users with `READ_ONLY_AUDITOR` role or above, supporting filtering by `outletId`, action type, and date range.
5. WHEN an AuditLog query is executed, THE API SHALL return results within 5 seconds for queries spanning up to 90 days of data.

---

### Requirement 14 — Revenue Reporting and Export

**User Story:** As an OUTLET_MANAGER, I want to view revenue summaries and export transaction history as a PDF, so that I can reconcile daily takings and share reports with management.

#### Acceptance Criteria

1. THE API SHALL provide a reporting endpoint that returns aggregated revenue statistics for a specified date range and `outletId`, including total revenue, revenue by payment method, count of washes by service type, and total vehicle count.
2. THE API SHALL restrict the reporting endpoint to Users with `SUPERVISOR` role or above for their assigned `outletId`.
3. THE API SHALL provide a transaction history endpoint returning paginated WashRecords with `WashStatus` of `Completed` for a specified date range and `outletId`, ordered by completion timestamp descending.
4. WHEN a PDF export is requested, THE API SHALL generate a PDF report containing the outlet name, date range, revenue summary, and a tabular transaction history, and SHALL return it as a downloadable file.
5. THE API SHALL restrict PDF export to Users with `OUTLET_MANAGER` role or above.
6. THE API SHALL NOT expose transaction data from one `outletId` in a report requested for a different `outletId`.

---

### Requirement 15 — Offline-First Mobile Operation

**User Story:** As a SERVICE_AGENT, I want the Mobile App to remain functional when the device has no network connectivity, so that wash operations are not interrupted by connectivity loss.

#### Acceptance Criteria

1. THE Mobile App SHALL allow SERVICE_AGENTs to create WashRecords, capture images, and record WashStatus transitions while the device has no network connectivity, storing all operations in the SyncQueue.
2. WHEN network connectivity is restored, THE Mobile App SHALL automatically synchronise all pending SyncQueue operations with the API in the order they were created.
3. THE Mobile App SHALL display a visible connectivity status indicator showing whether the device is online or offline.
4. WHEN a SyncQueue operation conflicts with a server-side state change, THE Mobile App SHALL surface the conflict to the User with the server-side state and the locally queued state, and SHALL require the User to resolve the conflict before proceeding.
5. THE Mobile App SHALL deduplicate upload operations so that a single image is not uploaded more than once, using the SHA-256 checksum as the deduplication key.
6. WHILE the Mobile App is synchronising pending operations, THE Mobile App SHALL display a sync progress indicator showing the number of remaining operations.

---

### Requirement 16 — API Standards

**User Story:** As a developer integrating with the Platform, I want all API endpoints to follow consistent versioning, pagination, and error conventions, so that client code is predictable and maintainable.

#### Acceptance Criteria

1. THE API SHALL prefix all endpoint paths with `/api/v1/`.
2. THE API SHALL return all list endpoints with a paginated response envelope containing `data`, `page`, `pageSize`, `totalCount`, and `totalPages` fields.
3. IF a request payload fails validation, THEN THE API SHALL return an HTTP 422 response with a structured error body containing a `code` field, a human-readable `message` field, and a `fields` array identifying each invalid field and the reason for rejection.
4. IF an internal server error occurs, THEN THE API SHALL return an HTTP 500 response with a structured error body containing a `code` field and a `message` field, without exposing stack traces or internal implementation details.
5. THE API SHALL include an `X-Request-Id` header in every response, containing a unique identifier for the request, to facilitate log correlation.
6. THE API SHALL validate all request payloads against defined schemas before executing any business logic.

---

### Requirement 17 — Pricing Configuration

**User Story:** As an OUTLET_MANAGER or ORG_ADMIN, I want outlet wash prices keyed by vehicle category and service type, so that pricing reflects local rates without a code deployment.

#### Acceptance Criteria

1. THE API SHALL store pricing rules per `outletId`, keyed by vehicle category and service type.
2. THE API SHALL restrict pricing rule **mutations** (create, update, delete) to Users with `ORG_ADMIN` role or above for the relevant organisation (or higher in the role hierarchy); read-only listing for front-of-house staff is specified in Acceptance Criterion 6.
3. WHEN a WashRecord is created, THE API SHALL resolve the price by looking up the outlet's pricing rules for the submitted vehicle category and service type, and SHALL store the resolved price on the WashRecord.
4. THE API SHALL return an HTTP 422 response if a vehicle entry request specifies a vehicle category or service type for which no pricing rule exists in the outlet's configuration.
5. THE API SHALL generate an AuditLog entry whenever a pricing rule is created, updated, or deleted, recording the acting User, the `outletId`, and the previous and new values.
6. THE API SHALL expose read-only listing of active pricing rules for the authenticated user's `outletId` via `GET /api/v1/pricing/rules`, accessible at minimum to authenticated `SERVICE_AGENT` Users for kiosk and intake UIs.

---

### Requirement 18 — Observability and Monitoring

**User Story:** As a SUPER_ADMIN, I want centralised logs, error tracking, and job monitoring, so that I can detect and diagnose failures before they affect users.

#### Acceptance Criteria

1. THE API SHALL emit structured JSON log entries for every request, including `X-Request-Id`, HTTP method, path, response status code, and response time in milliseconds.
2. THE API SHALL NOT include credential values, JWT secrets, customer PII, raw image URLs, or payment information in any log entry.
3. THE AIService SHALL emit a structured log entry for every job enqueued, started, completed, and failed, including `processingId`, `imageId`, and elapsed time.
4. WHEN a critical failure occurs in the API or AIService, THE Platform SHALL generate an alert through the configured alerting channel within 60 seconds of the failure.
5. THE API SHALL expose a health-check endpoint at `/api/v1/health` that returns HTTP 200 with a JSON body indicating the status of the API, database connection, storage provider connection, and AI job queue depth.

---

### Requirement 19 — Data Privacy and Compliance

**User Story:** As an ORG_ADMIN, I want to support customer data export and deletion requests, so that the organisation can comply with data privacy regulations.

#### Acceptance Criteria

1. THE API SHALL provide an endpoint that exports all data associated with a given `customerId` as a structured JSON document, accessible to Users with `ORG_ADMIN` role or above.
2. THE API SHALL provide an endpoint that initiates deletion of all personal data associated with a given `customerId`, accessible to Users with `ORG_ADMIN` role or above.
3. WHEN a customer deletion is initiated, THE API SHALL anonymise the Customer record by replacing name and phone fields with placeholder values, and SHALL schedule associated ImageRecords for archival according to the active RetentionPolicy before permanent deletion.
4. THE API SHALL record customer consent flags on the Customer entity and SHALL expose an endpoint to update consent flags.
5. THE API SHALL generate an AuditLog entry for every customer data export and every customer deletion request, recording the acting User and the affected `customerId`.

---

### Requirement 20 — Shared Kiosk Terminal Authentication

**User Story:** As a SERVICE_AGENT at a kiosk, I want to unlock a shared terminal with an outlet PIN and receive a normal session token, so that I do not have to expose personal passwords on-site.

#### Acceptance Criteria

1. THE API SHALL expose `POST /api/v1/auth/kiosk` accepting a JSON body `{ "accessPin": string }`, without requiring a prior JWT on that request (public-to-kiosk ingress only — network policy still applies).
2. THE API SHALL compare `accessPin` to a kiosk secret provided by environment variable `KIOSK_ACCESS_PIN` (developers MAY omit it in controlled development environments only where a documented default PIN is acceptable).
3. WHEN the kiosk PIN fails validation, THE API SHALL reject the attempt with HTTP 401 and SHALL write an AuditLog entry of type `USER_LOGIN_FAILED` for the kiosk channel with no customer PII in the audit metadata.
4. WHEN the kiosk PIN validates, THE API SHALL issue the same JWT and refresh-token artefacts as Requirement 2 for a predetermined active User designated by email `KIOSK_AGENT_EMAIL` or `DEMO_AGENT_EMAIL` fallback, resolving that User via the canonical user store.
5. THE API SHALL emit a successful `USER_LOGIN` audit entry identifying the kiosk-issued User, with audit metadata tagging the kiosk channel only (no plaintext PIN stored).
6. THE Mobile App and Web intake clients MAY use kiosk login interchangeably with personal login for queue and wash workflows, preserving Requirement 8 (notifications remain server-side).

---

### Requirement 21 — Controlled Development Bootstrap

**User Story:** As a developer, I want repeatable demo users, outlets, and pricing rules on first local run so that kiosk, mobile, and web clients can integrate without manual data entry.

#### Acceptance Criteria

1. WHEN the API runs in development mode (`NODE_ENV=development` or vendor-equivalent bootstrap flag), THE API MAY execute a **development-only seed** routine that inserts deterministic Tenant, Outlet, User, PricingRule, and related records documented in onboarding materials for that repository.
2. THE development seed MUST NOT silently enable production tenancy bypass; seeded credentials MUST NOT be reused in deployed environments unless operators explicitly rotate secrets.
3. THE API SHALL preserve Requirements 4.5 and 18.2 for logging: seeded passwords MUST NOT appear in logs (only acknowledgement that seed completed or failed).
