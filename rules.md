# Car Wash Management Platform — Engineering Rules

## 1. Core Principles

The generated system MUST:

1. Preserve and extend the business logic from the provided sample code.
2. Refactor duplicated or tightly coupled logic into reusable modules.
3. Prioritize:
   - scalability
   - maintainability
   - security
   - auditability
   - offline tolerance
   - multi-outlet support
4. Never hardcode credentials, tokens, API keys, or storage paths.
5. Follow clean architecture and domain-driven separation where practical.

---

# 2. System Architecture Requirements

The platform consists of:

1. Mobile Application
   - Used by service personnel
   - Handles onboarding, wash workflow, image capture, customer lookup
   - Must support intermittent connectivity

2. Backend Services
   - Authentication
   - Customer management
   - Outlet management
   - Wash lifecycle management
   - Image processing pipeline
   - Audit logging
   - Permission management

3. Image Processing Service
   - HuggingFace-based processing
   - Vehicle image analysis
   - Scratch/body-state verification
   - Before/after comparison support

4. Cloud Storage Layer
   - **Amazon S3** is the authoritative blob store for wash images (aligned with SnapView’s single-bucket / prefix conventions).
   - All access goes through an internal **`StorageProvider` abstraction**.
   - Do not couple business logic directly to SDK calls outside adapter code.

---

# 3. Mandatory Architectural Standards

## 3.1 Layer Separation

The system MUST separate:

- UI Layer
- Domain Layer
- Service Layer
- Data Access Layer
- Storage Layer
- AI Processing Layer
- Permission Layer

No UI component may directly access storage APIs.

---

## 3.2 Storage Abstraction

All storage access MUST go through a storage adapter interface.

Example:

```ts
interface StorageProvider {
  uploadFile()
  deleteFile()
  generateSignedUrl()
  archiveFile()
  moveToColdStorage()
}
```

Implementations MUST NOT bypass the abstraction with direct blob-store SDK usage from domain or controller layers (`StorageProvider` is the boundary to S3 in production).

---

## 3.3 API Standards

All APIs MUST:

- be versioned
- support pagination
- support audit metadata
- validate payloads
- return structured errors

Preferred:

```txt
/api/v1/
```

---

# 4. Multi-Outlet Management Rules

The system MUST support:

- multiple outlets
- outlet-level isolation
- regional administration
- franchise scaling

Each entity MUST contain:

```txt
tenantId
organizationId
outletId
createdBy
createdAt
updatedAt
```

---

## 4.1 Data Isolation

Outlet users MUST NOT access data from other outlets unless explicitly granted.

Access checks MUST occur:
- server-side
- per request
- per resource

---

## 4.2 Outlet Scalability

Kiro SHOULD optimize for:
- 1000+ outlets
- 100K+ customers
- millions of image assets

Avoid:
- monolithic outlet-specific logic
- hardcoded outlet workflows

---

# 5. Authentication & Authorization

## 5.1 Authentication

Preferred:
- OAuth2
- Google Sign-In
- JWT-based session tokens

Tokens MUST:
- expire
- rotate
- support revocation

---

## 5.2 Hierarchical Permission Model

The system MUST support role hierarchy.

Minimum roles:

```txt
SUPER_ADMIN
ORG_ADMIN
REGIONAL_MANAGER
OUTLET_MANAGER
SUPERVISOR
SERVICE_AGENT
READ_ONLY_AUDITOR
```

---

## 5.3 Permission Principles

Permissions MUST be:

- role-based
- resource-scoped
- auditable
- revocable

Never rely solely on frontend checks.

---

## 5.4 Sensitive Actions

The following MUST require elevated permissions:

- deleting customer records
- deleting wash records
- deleting evidence images
- exporting customer data
- modifying retention policies
- changing outlet ownership
- granting admin access

---

# 6. Customer & Vehicle Data Rules

## 6.1 Customer Records

Customer entities SHOULD support:

```txt
customerId
name
phone
vehicleNumber
vehicleType
washHistory
loyaltyData
consentFlags
```

---

## 6.2 Vehicle Wash Lifecycle

Each wash event SHOULD contain:

```txt
washId
vehicleId
outletId
assignedStaff
startTime
endTime
status
beforeImages
afterImages
inspectionNotes
```

---

# 7. Image Capture & Legal Retention Rules

## 7.1 Mandatory Image Categories

The system MUST support:

- onboarding images
- pre-wash inspection images
- post-wash images
- damage evidence images

---

## 7.2 Legal Retention Requirement

Latest wash-process images MUST be retained for:

```txt
minimum: 3 months
```

Purpose:
- legal defense
- damage disputes
- insurance verification
- fraud prevention

---

## 7.3 Retention Enforcement

Kiro MUST implement:

- automated retention policies
- scheduled cleanup jobs
- archival workflows
- soft-delete support before permanent deletion

---

## 7.4 Immutable Evidence Handling

Evidence images SHOULD support:

- checksum validation
- tamper detection
- immutable audit references

Preferred:
- SHA-256 hashing
- signed metadata
- append-only audit logs

---

## 7.5 Image Metadata

Every uploaded image SHOULD store:

```txt
imageId
washId
customerId
outletId
timestamp
capturedBy
deviceId
checksum
processingStatus
retentionExpiry
```

---

# 8. AI / HuggingFace Processing Rules

## 8.1 AI Isolation

AI processing MUST run as an isolated service.

The mobile app MUST NOT directly invoke HuggingFace inference.

---

## 8.2 Processing Queue

Long-running image processing MUST use:
- async jobs
- queue workers
- retry policies

---

## 8.3 AI Result Auditability

AI outputs MUST include:

```txt
modelVersion
processingTimestamp
confidenceScore
processingId
```

---

## 8.4 Model Upgradability

Kiro MUST avoid tightly coupling logic to a single model version.

Models SHOULD be replaceable without rewriting business logic.

---

# 9. Security Requirements

## 9.1 Encryption

Sensitive data MUST use:

- HTTPS/TLS in transit
- encryption at rest

---

## 9.2 Secrets Management

Secrets MUST:
- never exist in source code
- never exist in logs
- use environment variables or secret managers

---

## 9.3 Logging Rules

Logs MUST NOT expose:
- auth tokens
- customer PII
- raw image URLs
- payment information

---

## 9.4 Audit Logging

Critical actions MUST generate audit logs.

Examples:
- login
- image deletion
- permission changes
- customer export
- retention override

Audit logs SHOULD be immutable.

---

# 10. Offline & Sync Rules

Mobile workflow SHOULD support:

- offline image capture
- deferred upload
- retry synchronization
- conflict handling

Uploads MUST:
- resume safely
- avoid duplication
- verify integrity after sync

---

# 11. Performance & Scalability

Kiro SHOULD optimize for:

- low-bandwidth mobile usage
- compressed image uploads
- CDN-friendly image delivery
- lazy loading
- background processing

---

## 11.1 Image Optimization

The system SHOULD:
- generate thumbnails
- store compressed variants
- separate original vs preview assets

---

# 12. Database Design Rules

## 12.1 Required Principles

Database schema MUST support:

- indexing
- partitioning readiness
- soft deletes
- audit timestamps

---

## 12.2 Avoid

Kiro MUST avoid:

- deeply nested relational dependencies
- unbounded arrays
- blob storage inside database rows

---

# 13. Observability & Monitoring

The system SHOULD include:

- centralized logs
- error tracking
- job monitoring
- upload monitoring
- AI pipeline monitoring

Critical failures MUST generate alerts.

---

# 14. Compliance & Privacy

The system MUST support:

- customer data export
- customer deletion requests
- retention enforcement
- consent tracking

---

# 15. Code Quality Rules

Kiro MUST:

- generate modular code
- avoid duplicate logic
- write reusable services
- maintain consistent naming
- add type safety where possible
- include validation
- include error handling

---

## 15.1 Testing Requirements

Generated code SHOULD include:

- unit tests
- integration tests
- API validation tests
- permission tests
- storage adapter tests

---

# 16. Future-Proofing Rules

Kiro SHOULD design for future support of:

- QR-based wash tracking
- customer mobile apps
- payment integration
- subscription plans
- AI damage scoring
- analytics dashboards
- franchise reporting
- multi-country deployment

---

# 17. Forbidden Practices

Kiro MUST NOT:

- hardcode Google Drive folder IDs
- directly expose storage credentials
- bypass permission checks
- permanently delete evidence immediately
- trust client-side validation alone
- store raw passwords
- tightly couple AI logic to UI
- place business logic inside controllers/widgets

---

# 18. Preferred Technology Patterns

Preferred patterns:

- Repository Pattern
- Service Layer Pattern
- Adapter Pattern
- Queue-based async processing
- Event-driven processing for uploads
- Dependency Injection

---

# 19. Recommended Storage Lifecycle

Recommended image lifecycle:

```txt
Capture
→ Temporary Upload
→ Virus/Safety Scan
→ Metadata Registration
→ AI Processing
→ Evidence Lock
→ Active Retention (3 months)
→ Archive
→ Scheduled Deletion
```

---

# 20. Final Rule

When extending the sample code:

1. Preserve working business logic.
2. Refactor unsafe or non-scalable implementations.
3. Prefer extensibility over shortcuts.
4. Prefer secure defaults.
5. Ensure every major feature supports:
   - auditing
   - permissions
   - scalability
   - storage abstraction
   - future multi-tenant expansion.
