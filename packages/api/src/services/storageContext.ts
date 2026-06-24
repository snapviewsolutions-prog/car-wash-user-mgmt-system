import { AuthContext } from '../middleware/authGuard';
import { AppError } from '../shared/errors';
import { auditServiceInstance } from '../modules/audit/AuditService';

/** Resolved S3 bucket + key prefix for a tenant-scoped request (Phase 2 model 2b). */
export interface StorageContext {
  bucket: string;
  /** Prefix including `customer_id=…/` root — no leading slash. */
  keyPrefix: string;
  customerId: string;
}

function normalizeCustomerId(raw: string): string {
  return raw.trim().replace(/[^a-zA-Z0-9_-]/g, '_');
}

/**
 * P2.2 — picks bucket/key root from authenticated identity.
 * Wrong or missing customer scope ⇒ 403 + audit (fail closed).
 */
export function resolveStorageContext(auth: AuthContext, requestedCustomerId?: string): StorageContext {
  const authCustomerId = auth.customerId?.trim();
  const effectiveCustomerId = (requestedCustomerId?.trim() || authCustomerId || '').trim();

  if (!effectiveCustomerId) {
    void auditServiceInstance.log({
      tenantId: auth.tenantId,
      organizationId: auth.organizationId,
      outletId: auth.outletId,
      userId: auth.userId,
      actionType: 'IMAGE_DELETED',
      resourceId: 'storage',
      resourceType: 'StorageContext',
      ipAddress: '0.0.0.0',
      metadata: { reason: 'missing_customer_id' },
    });
    throw new AppError(
      403,
      'STORAGE_TENANT_FORBIDDEN',
      'Storage access requires a customer_id claim on the session.',
    );
  }

  if (requestedCustomerId && authCustomerId && normalizeCustomerId(requestedCustomerId) !== normalizeCustomerId(authCustomerId)) {
    void auditServiceInstance.log({
      tenantId: auth.tenantId,
      organizationId: auth.organizationId,
      outletId: auth.outletId,
      userId: auth.userId,
      actionType: 'IMAGE_DELETED',
      resourceId: requestedCustomerId,
      resourceType: 'StorageContext',
      ipAddress: '0.0.0.0',
      metadata: {
        reason: 'cross_tenant_storage',
        authCustomerId,
        requestedCustomerId,
      },
    });
    throw new AppError(
      403,
      'STORAGE_TENANT_FORBIDDEN',
      'Cross-customer storage access is not permitted.',
    );
  }

  const bucket =
    process.env.NODE_ENV === 'test'
      ? process.env.AWS_S3_BUCKET?.trim() || 'test-bucket'
      : process.env.AWS_S3_BUCKET?.trim();
  if (!bucket) {
    throw new AppError(500, 'STORAGE_NOT_CONFIGURED', 'AWS_S3_BUCKET is not configured.');
  }

  const orgPrefix = (process.env.AWS_S3_KEY_PREFIX || '').replace(/^\/+|\/+$/g, '');
  const customerRoot = `customer_id=${normalizeCustomerId(effectiveCustomerId)}`;
  const keyPrefix = [orgPrefix, customerRoot].filter(Boolean).join('/');

  return {
    bucket,
    keyPrefix,
    customerId: effectiveCustomerId,
  };
}
