/**
 * Property-based tests for Platform Infrastructure and Adapters
 *
 * Feature: car-wash-management-platform
 * Property 11: Image Checksum Round-Trip
 * Property 12: ImageRecord Retention
 * Property 13: Damage-Evidence Retention Protection
 * Property 14: AuditLog Immutability
 * Property 15: Audit Log Filter Correctness
 * Property 21: Upload Deduplication
 *
 * **Validates: Requirements 9.3, 11.1, 12.1, 12.2, 12.3, 12.4, 12.5, 13.2, 13.4, 21.1**
 */

import * as fc from 'fast-check';
import crypto from 'crypto';
import { v4 as uuidv4 } from 'uuid';
import { ImageService } from '../../src/modules/image/ImageService';
import { ImageRepository } from '../../src/modules/image/ImageRepository';
import { RetentionService } from '../../src/modules/retention/RetentionService';
import { AuditRepository } from '../../src/modules/audit/AuditRepository';
import { AuditService } from '../../src/modules/audit/AuditService';
import {
  arbUser,
  arbId,
  arbAuditAction,
  arbTenantContext,
} from './arbitraries';
import { InMemoryDb, createTimestamp } from '../../src/repositories/InMemoryDb';
import { ImageCategory, ImageRecord, AuditLog } from '@carwash/shared';
import { AppError } from '../../src/shared/errors';
import { AuthContext } from '../../src/middleware/authGuard';

describe('Feature: car-wash-management-platform — Infrastructure Property Tests', () => {
  let imageService: ImageService;
  let imageRepository: ImageRepository;
  let retentionService: RetentionService;
  let auditRepository: AuditRepository;
  let auditService: AuditService;

  beforeEach(() => {
    InMemoryDb.clearAll();
    imageService = new ImageService();
    imageRepository = new ImageRepository();
    retentionService = new RetentionService();
    auditRepository = new AuditRepository();
    auditService = new AuditService();
  });

  /**
   * Property 11: Image Checksum Round-Trip
   */
  it('Property 11: Accepts matching SHA-256 buffer hashes and rejects mismatches with HTTP 422', async () => {
    await fc.assert(
      fc.asyncProperty(
        arbUser('SERVICE_AGENT'),
        fc.string(), // Random file content
        fc.constantFrom<ImageCategory>('onboarding', 'post-wash', 'damage-evidence'),
        fc.boolean(), // Does the checksum payload match
        async (agentContext, content, category, hasMatch) => {
          const auth: AuthContext = {
            userId: agentContext.userId,
            tenantId: agentContext.tenantId,
            organizationId: agentContext.organizationId,
            outletId: agentContext.outletId,
            role: agentContext.role,
            customerId: agentContext.customerId,
          };
          const buffer = Buffer.from(content, 'utf-8');
          const correctChecksum = crypto.createHash('sha256').update(buffer).digest('hex');
          const payloadChecksum = hasMatch ? correctChecksum : correctChecksum + 'invalid';

          const payload = {
            washId: 'wash-123',
            customerId: 'cust-123',
            imageCategory: category,
            checksum: payloadChecksum,
          };

          if (hasMatch) {
            const record = await imageService.uploadImage(payload, buffer, 'test.jpg', auth);
            return record.checksum === correctChecksum && record.fileSize === buffer.length;
          } else {
            let threw422 = false;
            try {
              await imageService.uploadImage(payload, buffer, 'test.jpg', auth);
            } catch (err) {
              if (err instanceof AppError && err.statusCode === 422 && err.code === 'IMAGE_CHECKSUM_MISMATCH') {
                threw422 = true;
              }
            }
            return threw422;
          }
        }
      ),
      { numRuns: 100 }
    );
  });

  /**
   * Property 12: ImageRecord Retention
   */
  it('Property 12: Standard images expire in 7 days, and daily sweep archives expired files to cold storage', async () => {
    await fc.assert(
      fc.asyncProperty(
        arbUser('SERVICE_AGENT'),
        fc.string(),
        fc.boolean(), // Is image expired in this run
        async (agentContext, content, isExpired) => {
          InMemoryDb.clearAll();
          const auth: AuthContext = {
            userId: agentContext.userId,
            tenantId: agentContext.tenantId,
            organizationId: agentContext.organizationId,
            outletId: agentContext.outletId,
            role: agentContext.role,
            customerId: agentContext.customerId,
          };
          const buffer = Buffer.from(content, 'utf-8');
          const checksum = crypto.createHash('sha256').update(buffer).digest('hex');

          // Upload image
          const record = await imageService.uploadImage(
            {
              washId: 'wash-123',
              customerId: 'cust-123',
              imageCategory: 'onboarding',
              checksum,
            },
            buffer,
            'capture.jpg',
            auth
          );

          // Verify 7 days retention is configured
          const diffDays = Math.round(
            (record.retentionExpiry!.toMillis() - record.createdAt.toMillis()) / (1000 * 60 * 60 * 24)
          );
          if (diffDays !== 7) return false;

          // Perform sweep simulation
          if (isExpired) {
            // Adjust retentionExpiry to yesterday to simulate expired status
            const yesterday = new Date();
            yesterday.setDate(yesterday.getDate() - 1);
            await imageRepository.update(record.imageId, { retentionExpiry: createTimestamp(yesterday) });

            InMemoryDb.auditLogs = []; // Reset logs

            const result = await retentionService.processExpiredImages();
            const retrieved = await imageRepository.findById(record.imageId);

            const hasArchiveAuditLog =
              InMemoryDb.auditLogs.length === 1 &&
              InMemoryDb.auditLogs[0].actionType === 'RETENTION_DELETED' &&
              InMemoryDb.auditLogs[0].resourceId === record.imageId;

            return (
              result.archivedCount === 1 &&
              retrieved !== null &&
              retrieved.isDeleted === true &&
              hasArchiveAuditLog
            );
          } else {
            // Sweep should not touch non-expired image
            const result = await retentionService.processExpiredImages();
            const retrieved = await imageRepository.findById(record.imageId);
            return result.archivedCount === 0 && retrieved !== null && retrieved.isDeleted === false;
          }
        }
      ),
      { numRuns: 100 }
    );
  });

  /**
   * Property 13: Damage-Evidence Retention Protection
   */
  it('Property 13: Damage Evidence images never expire and throw 403 RETENTION_PROTECTED on delete requests', async () => {
    await fc.assert(
      fc.asyncProperty(
        arbUser('SERVICE_AGENT'),
        fc.string(),
        async (agentContext, content) => {
          const auth: AuthContext = {
            userId: agentContext.userId,
            tenantId: agentContext.tenantId,
            organizationId: agentContext.organizationId,
            outletId: agentContext.outletId,
            role: agentContext.role,
            customerId: agentContext.customerId,
          };
          const buffer = Buffer.from(content, 'utf-8');
          const checksum = crypto.createHash('sha256').update(buffer).digest('hex');

          // Upload Damage Evidence
          const record = await imageService.uploadImage(
            {
              washId: 'wash-123',
              customerId: 'cust-123',
              imageCategory: 'damage-evidence',
              checksum,
            },
            buffer,
            'evidence.jpg',
            auth
          );

          // Verify damage evidence never expires (retentionExpiry is null)
          if (record.retentionExpiry !== null) return false;

          // Try to delete: must fail with HTTP 403
          let failedWith403 = false;
          try {
            await imageService.softDeleteImage(record.imageId, auth, '127.0.0.1');
          } catch (err) {
            if (err instanceof AppError && err.statusCode === 403 && err.code === 'RETENTION_PROTECTED') {
              failedWith403 = true;
            }
          }

          const retrieved = await imageRepository.findById(record.imageId);
          return failedWith403 && retrieved !== null && retrieved.isDeleted === false;
        }
      ),
      { numRuns: 100 }
    );
  });

  /**
   * Property 14: AuditLog Immutability
   */
  it('Property 14: AuditLog is append-only with no update or delete operations available', () => {
    const hasUpdate = 'update' in auditRepository;
    const hasDelete = 'delete' in auditRepository;
    expect(hasUpdate).toBe(false);
    expect(hasDelete).toBe(false);
  });

  /**
   * Property 15: Audit Log Filter Correctness
   */
  it('Property 15: Filtering audit logs by outletId, actionType, and dateRange returns correct matches', async () => {
    await fc.assert(
      fc.asyncProperty(
        fc.array(
          fc.record({
            tenantId: fc.uuid(),
            organizationId: fc.uuid(),
            outletId: fc.uuid(),
            userId: fc.uuid(),
            actionType: arbAuditAction,
            resourceId: fc.uuid(),
            resourceType: fc.constant('User'),
            ipAddress: fc.ipV4(),
            timestampOffset: fc.integer({ min: -10, max: 10 }), // Days offset from now
          }),
          { minLength: 10, maxLength: 50 }
        ),
        fc.boolean(), // Filter by outletId?
        fc.boolean(), // Filter by actionType?
        fc.boolean(), // Filter by dateRange?
        async (logsPayload, useOutletFilter, useActionFilter, useDateFilter) => {
          InMemoryDb.auditLogs = [];

          const now = new Date();

          // Seed generated logs
          for (const item of logsPayload) {
            const time = new Date(now.getTime() + item.timestampOffset * 24 * 60 * 60 * 1000);
            const entry: AuditLog = {
              auditId: uuidv4(),
              tenantId: item.tenantId,
              organizationId: item.organizationId,
              outletId: item.outletId,
              userId: item.userId,
              actionType: item.actionType,
              resourceId: item.resourceId,
              resourceType: item.resourceType,
              ipAddress: item.ipAddress,
              timestamp: createTimestamp(time),
            };
            await auditRepository.create(entry);
          }

          // Choose random target filters from first log
          const first = InMemoryDb.auditLogs[0];
          const filterOutlet = useOutletFilter ? first.outletId : undefined;
          const filterAction = useActionFilter ? first.actionType : undefined;
          
          // Define yesterday to tomorrow range
          const startDate = useDateFilter ? new Date(now.getTime() - 2 * 24 * 60 * 60 * 1000) : undefined;
          const endDate = useDateFilter ? new Date(now.getTime() + 2 * 24 * 60 * 60 * 1000) : undefined;

          const results = await auditService.queryLogs(
            {
              outletId: filterOutlet,
              actionType: filterAction,
              startDate,
              endDate,
            },
            { page: 1, pageSize: 200 }
          );

          // Manually verify expected count
          let expectedLogs = [...InMemoryDb.auditLogs];

          if (filterOutlet) {
            expectedLogs = expectedLogs.filter((l) => l.outletId === filterOutlet);
          }
          if (filterAction) {
            expectedLogs = expectedLogs.filter((l) => l.actionType === filterAction);
          }
          if (startDate) {
            expectedLogs = expectedLogs.filter((l) => l.timestamp.toMillis() >= startDate.getTime());
          }
          if (endDate) {
            expectedLogs = expectedLogs.filter((l) => l.timestamp.toMillis() <= endDate.getTime());
          }

          return results.totalCount === expectedLogs.length;
        }
      ),
      { numRuns: 100 }
    );
  });

  /**
   * Property 21: Upload Deduplication
   */
  it('Property 21: Uploading an identical checksum and washId pair returns the original record without creating duplicates', async () => {
    await fc.assert(
      fc.asyncProperty(
        arbUser('SERVICE_AGENT'),
        fc.string(),
        async (agentContext, content) => {
          InMemoryDb.clearAll();
          const auth: AuthContext = {
            userId: agentContext.userId,
            tenantId: agentContext.tenantId,
            organizationId: agentContext.organizationId,
            outletId: agentContext.outletId,
            role: agentContext.role,
            customerId: agentContext.customerId,
          };
          const buffer = Buffer.from(content, 'utf-8');
          const checksum = crypto.createHash('sha256').update(buffer).digest('hex');

          const payload = {
            washId: 'wash-dedup-123',
            customerId: 'cust-dedup-123',
            imageCategory: 'onboarding' as ImageCategory,
            checksum,
          };

          const initialFilesCount = InMemoryDb.images.size;

          // First upload
          const first = await imageService.uploadImage(payload, buffer, 'entry.jpg', auth);

          // Second upload
          const second = await imageService.uploadImage(payload, buffer, 'entry_dup.jpg', auth);

          // Verify same object returned and no second entity created in DB
          return (
            first.imageId === second.imageId &&
            InMemoryDb.images.size === initialFilesCount + 1
          );
        }
      ),
      { numRuns: 100 }
    );
  });
});
