/**
 * @carwash/shared — Domain interfaces and types for the Car Wash Management Platform.
 *
 * All packages import shared types from this entry point:
 *   import { WashRecord, WashStatus } from '@carwash/shared';
 */

// ---------------------------------------------------------------------------
// Primitive / scalar types
// ---------------------------------------------------------------------------

/**
 * Represents a Firestore Timestamp-compatible value.
 * Using a structural type so the shared package has no Firebase dependency.
 */
export interface Timestamp {
  seconds: number;
  nanoseconds: number;
  toDate(): Date;
  toMillis(): number;
}

// ---------------------------------------------------------------------------
// Role and hierarchy
// ---------------------------------------------------------------------------

export type Role =
  | 'SUPER_ADMIN'
  | 'ORG_ADMIN'
  | 'REGIONAL_MANAGER'
  | 'OUTLET_MANAGER'
  | 'SUPERVISOR'
  | 'SERVICE_AGENT'
  | 'READ_ONLY_AUDITOR';

/**
 * Role hierarchy ordered from lowest to highest authority.
 * Index 0 = least privileged, last index = most privileged.
 */
export const ROLE_HIERARCHY: Role[] = [
  'READ_ONLY_AUDITOR',
  'SERVICE_AGENT',
  'SUPERVISOR',
  'OUTLET_MANAGER',
  'REGIONAL_MANAGER',
  'ORG_ADMIN',
  'SUPER_ADMIN',
];

// ---------------------------------------------------------------------------
// Base entity — every persisted document inherits these fields (Requirement 1.1)
// ---------------------------------------------------------------------------

export interface BaseEntity {
  /** Top-level billing and isolation boundary */
  tenantId: string;
  /** Business entity within a Tenant */
  organizationId: string;
  /** Single physical car wash location */
  outletId: string;
  /** userId of the User who created this record */
  createdBy: string;
  /** Server-side UTC creation timestamp */
  createdAt: Timestamp;
  /** Server-side UTC last-update timestamp */
  updatedAt: Timestamp;
}

// ---------------------------------------------------------------------------
// User
// ---------------------------------------------------------------------------

export interface User extends BaseEntity {
  userId: string;
  email: string;
  displayName: string;
  /** bcrypt hash with per-record salt; null for OAuth-only users */
  passwordHash?: string;
  role: Role;
  isActive: boolean;
  revokedAt?: Timestamp;
  lastLoginAt?: Timestamp;
  /** Amazon Cognito `sub` after post-confirmation / admin invite provisioning */
  cognitoSub?: string;
  /** Storage / billing customer scope from JWT `custom:customer_id` when applicable */
  customerId?: string;
}

// ---------------------------------------------------------------------------
// Customer and consent
// ---------------------------------------------------------------------------

export interface ConsentFlags {
  marketingConsent: boolean;
  dataRetentionConsent: boolean;
  updatedAt: Timestamp;
}

export interface Customer extends BaseEntity {
  customerId: string;
  /** Replaced with placeholder when anonymised */
  name: string;
  /** 10 decimal digits; replaced with placeholder when anonymised */
  phone: string;
  consentFlags: ConsentFlags;
  isAnonymised: boolean;
  anonymisedAt?: Timestamp;
}

// ---------------------------------------------------------------------------
// Vehicle
// ---------------------------------------------------------------------------

export type VehicleCategory = '2-Wheeler' | 'Hatchback' | 'Sedan' | 'SUV' | 'MPV';

export interface Vehicle extends BaseEntity {
  vehicleId: string;
  customerId: string;
  /** Pattern: [A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4} */
  plateNumber: string;
  category: VehicleCategory;
  make?: string;
  model?: string;
}

// ---------------------------------------------------------------------------
// Wash lifecycle
// ---------------------------------------------------------------------------

export type WashStatus = 'Pending' | 'In-Progress' | 'Completed' | 'Cancelled';

export type ServiceType = 'Full Wash' | 'Body Wash';

export type PaymentMethod = 'Cash' | 'UPI';

/**
 * Permitted WashStatus transitions.
 * Any (current, target) pair not present here is invalid and must return HTTP 409.
 */
export const VALID_TRANSITIONS: Record<WashStatus, WashStatus[]> = {
  Pending: ['In-Progress', 'Cancelled'],
  'In-Progress': ['Completed', 'Cancelled'],
  Completed: [],
  Cancelled: [],
};

export interface WashRecord extends BaseEntity {
  washId: string;
  vehicleId: string;
  customerId: string;
  plateNumber: string;
  vehicleCategory: VehicleCategory;
  serviceType: ServiceType;
  /** userId of the assigned staff member */
  assignedStaff: string;
  status: WashStatus;
  /** Price resolved from PricingRule at creation time */
  price: number;
  paymentMethod?: PaymentMethod;
  amountPaid?: number;
  startTime?: Timestamp;
  endTime?: Timestamp;
  cancelledAt?: Timestamp;
  deadline: Timestamp;
  /** True when deadline is within 15 minutes and status is Pending */
  deadlineWarning: boolean;
  remarks?: string;
  notificationSentAt?: Timestamp;
  notificationOutcome?: 'success' | 'failed';
  imageIds: string[];
  /** Linked vehicle profile from supervisor onboarding (Phase 6). */
  vehicleProfileId?: string;
  /** Clock anchor for retention (Phase 8) — set when treatment/wash completes. */
  treatmentCompletedAt?: Timestamp;
}

// ---------------------------------------------------------------------------
// Image
// ---------------------------------------------------------------------------

export type ImageCategory = 'onboarding' | 'pre-wash' | 'post-wash' | 'damage-evidence';

export interface ImageRecord extends BaseEntity {
  imageId: string;
  washId: string;
  customerId: string;
  /** userId of the User who captured the image */
  capturedBy?: string;
  deviceId?: string;
  imageCategory: ImageCategory;
  /** SHA-256 hex digest of the image bytes */
  checksum: string;
  /** Stable object key returned by StorageProvider (`fileId`); required for deletes after upload. */
  storageFileId?: string;
  processingStatus?: 'pending' | 'processing' | 'completed' | 'failed';
  /** Must be >= createdAt + 90 days */
  retentionExpiry: Timestamp | null;
  isDeleted: boolean;
  deletedAt?: Timestamp;
  deletedBy?: string;
  fileSize?: number;
  storageUri?: string;
  // AI result fields — populated by AIService after processing
  modelVersion?: string;
  processingTimestamp?: Timestamp;
  confidenceScore?: number;
  processingId?: string;
  // New VLM Description fields (Requirement complete)
  carNumber?: string;
  carType?: string;
  carColor?: string;
  carMakeModel?: string;
  visibleDamage?: string;
  qualitySummary?: string;
  interiorItems?: string;
  /** Six-segment capture id when uploaded via supervisor flow (Phase 9). */
  segmentId?: string;
}

// ---------------------------------------------------------------------------
// Vehicle profile & supervisor pipeline (Phases 6–9)
// ---------------------------------------------------------------------------

export type { VehicleSegmentId } from './vehicleSegments';
export {
  VEHICLE_SEGMENT_IDS,
  VEHICLE_SEGMENT_LABELS,
  normalizePlateKey,
} from './vehicleSegments';

export interface VehicleProfile {
  profileId: string;
  customerId: string;
  tenantId: string;
  outletId: string;
  plateNormalized: string;
  displayPlate: string;
  vehicleId?: string;
  blobPrefix: string;
  createdAt: Timestamp;
}

export interface VehicleProfileMedia {
  mediaId: string;
  profileId: string;
  segmentId: string;
  storageKey: string;
  captureOrder: number;
  hfJobId?: string;
  createdAt: Timestamp;
}

export interface TreatmentSession {
  sessionId: string;
  washId: string;
  supervisorId: string;
  customerSignOffStorageKey?: string;
  recommendationJsonVersion?: string;
  scratchAssessmentJson?: Record<string, unknown>;
  recommendations?: TreatmentRecommendation[];
  createdAt: Timestamp;
}

export interface TreatmentRecommendation {
  code: string;
  label: string;
  priority: 'low' | 'medium' | 'high';
  rationale: string;
}

export interface NotificationAttempt {
  attemptId: string;
  washId: string;
  channel: 'whatsapp' | 'sms' | 'supervisor_callback';
  providerMessageId?: string;
  status: 'queued' | 'sent' | 'delivered' | 'failed';
  createdAt: Timestamp;
}

export interface RetentionJob {
  jobId: string;
  resourceType: string;
  storageKey: string;
  deleteAfterUtc: Timestamp;
  createdAt: Timestamp;
}

export interface CoverageAssessment {
  passed: boolean;
  blurScore: number;
  width: number;
  height: number;
  overlapWarning?: string;
  retryRecommended: boolean;
}

// ---------------------------------------------------------------------------
// Audit log
// ---------------------------------------------------------------------------

export type AuditActionType =
  | 'USER_LOGIN'
  | 'USER_LOGIN_FAILED'
  | 'USER_LOGOUT'
  | 'ROLE_GRANTED'
  | 'ROLE_REVOKED'
  | 'WASH_CANCELLED'
  | 'IMAGE_DELETED'
  | 'IMAGE_ARCHIVED'
  | 'CUSTOMER_EXPORTED'
  | 'CUSTOMER_DELETED'
  | 'RETENTION_POLICY_MODIFIED'
  | 'OUTLET_OWNERSHIP_CHANGED'
  | 'PRICING_RULE_CREATED'
  | 'PRICING_RULE_UPDATED'
  | 'PRICING_RULE_DELETED'
  | 'NOTIFICATION_FAILED'
  | 'DEVICE_ENROLLED'
  | 'VEHICLE_PROFILE_CREATED'
  | 'TREATMENT_SIGNED_OFF'
  | 'RETENTION_DELETED'
  | 'SEGMENT_CAPTURED';

/**
 * AuditLog entries are NEVER updated or deleted (append-only).
 * Note: AuditLog does NOT extend BaseEntity — it has its own flat structure
 * to ensure immutability and avoid accidental updatedAt mutations.
 */
export interface AuditLog {
  auditId: string;
  tenantId: string;
  organizationId: string;
  outletId: string;
  /** userId of the acting User */
  userId: string;
  actionType: AuditActionType;
  /** Identifier of the affected resource */
  resourceId: string;
  /** Type name of the affected resource (e.g. 'WashRecord', 'User') */
  resourceType: string;
  /** Previous and new values for pricing changes, role changes, etc. */
  metadata?: Record<string, unknown>;
  ipAddress: string;
  timestamp: Timestamp;
}

// ---------------------------------------------------------------------------
// Pricing
// ---------------------------------------------------------------------------

export interface PricingRule extends BaseEntity {
  ruleId: string;
  vehicleCategory: VehicleCategory;
  serviceType: ServiceType;
  price: number;
  isActive: boolean;
}

// ---------------------------------------------------------------------------
// Offline sync queue (Mobile App — local only)
// ---------------------------------------------------------------------------

export interface SyncQueueEntry {
  /** UUID used as deduplication key */
  localId: string;
  operationType: 'CREATE_WASH' | 'UPDATE_WASH_STATUS' | 'UPLOAD_IMAGE';
  payload: unknown;
  /** SHA-256 hex digest for image upload operations */
  checksum?: string;
  status: 'pending' | 'in-flight' | 'completed' | 'failed';
  retryCount: number;
  /** Epoch milliseconds */
  createdAt: number;
  /** Epoch milliseconds */
  lastAttemptAt?: number;
}

// ---------------------------------------------------------------------------
// Storage abstraction
// ---------------------------------------------------------------------------

export interface UploadParams {
  fileBuffer: Buffer;
  mimeType: string;
  fileName: string;
  outletId: string;
  washId: string;
  imageCategory: ImageCategory;
}

export interface StorageFile {
  /** Opaque identifier assigned by the StorageProvider */
  fileId: string;
  /** Provider URI (e.g. `s3://bucket/key` for AWS). */
  storageUri: string;
  sizeBytes: number;
}

/**
 * All file storage operations go through this interface.
 * No module outside the StorageProvider implementation may import
 * provider-specific SDKs (e.g. `@aws-sdk/client-s3`) directly.
 */
export interface StorageProvider {
  uploadFile(params: UploadParams): Promise<StorageFile>;
  deleteFile(fileId: string): Promise<void>;
  generateSignedUrl(fileId: string, expiresInSeconds: number): Promise<string>;
  archiveFile(fileId: string): Promise<void>;
  moveToColdStorage(fileId: string): Promise<void>;
}

// ---------------------------------------------------------------------------
// API response envelopes (Requirement 16.2)
// ---------------------------------------------------------------------------

export interface PaginatedResponse<T> {
  data: T[];
  page: number;
  pageSize: number;
  totalCount: number;
  totalPages: number;
}

export interface ErrorResponse {
  code: string;
  message: string;
  /** Present on HTTP 422 responses only */
  fields?: Array<{ field: string; reason: string }>;
}

export type {
  DiscoveryTenantProfile,
  DiscoveryErrorResponse,
  OnboardingQrPayloadV1,
  ServerlessTenantResolveResponse,
} from './discovery';

export type { TenantFeatureFlags } from './tenantPolicy';
export {
  DEFAULT_TENANT_FEATURE_FLAGS,
  parseTenantFeatureFlags,
} from './tenantPolicy';

/** Lightweight image row embedded on wash detail responses. */
export interface WashImageSummary {
  imageId: string;
  segmentId?: string;
  imageCategory: ImageCategory;
  storageUri?: string;
  checksum: string;
  processingStatus?: ImageRecord['processingStatus'];
  createdAt: Timestamp;
}

export {
  WALKIN_PHONE_SENTINEL,
  buildTreatmentCompleteWhatsAppMessage,
  buildTreatmentCompleteWhatsAppLink,
  buildWhatsAppDeepLink,
  isNotifyableCustomerPhone,
} from './messaging';
