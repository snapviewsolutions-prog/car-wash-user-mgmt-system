import crypto from 'crypto';
import { v4 as uuidv4 } from 'uuid';
import { ImageRecord, ImageCategory, StorageFile } from '@carwash/shared';
import { ImageRepository } from './ImageRepository';
import { WashRepository } from '../wash/WashRepository';
import { getStorageProvider } from '../../adapters/storage';
import { resolveStorageContext } from '../../services/storageContext';
import { resolveStorageObjectKey } from '../../adapters/storage/storageKey';
import { aiQueueAdapterInstance } from '../../adapters/ai/AIQueueAdapter';
import { tenantPolicyServiceInstance } from '../../services/TenantPolicyService';
import { auditServiceInstance } from '../audit/AuditService';
import { AppError } from '../../shared/errors';
import { createTimestamp } from '../../repositories/InMemoryDb';
import { AuthContext } from '../../middleware/authGuard';
import { retentionServiceInstance } from '../retention/RetentionService';

export class ImageService {
  private imageRepository = new ImageRepository();
  private washRepository = new WashRepository();

  /**
   * Uploads an image, validating checksum and enqueuing an AI task.
   *
   * Requirement 9.3: Validate SHA-256 checksum on receipt.
   * Requirement 11.1: Image capture pipeline. Checksum match -> Upload to S3 -> ImageRecord creation.
   * Requirement 11.2: Enqueue AI processing job on confirmed upload.
   * Requirement 12.1: Default retention is 90 days.
   * Requirement 12.3: Damage Evidence images NEVER expire (retentionExpiry = null).
   * Requirement 21.1: Deduplication based on checksum + washId.
   */
  async uploadImage(
    payload: {
      washId: string;
      customerId: string;
      imageCategory: ImageCategory;
      checksum: string;
      segmentId?: string;
    },
    fileBuffer: Buffer,
    fileName: string,
    auth: AuthContext
  ): Promise<ImageRecord> {
    // 1. Checksum validation
    const calculatedChecksum = crypto.createHash('sha256').update(fileBuffer).digest('hex');
    if (calculatedChecksum !== payload.checksum) {
      throw new AppError(
        422,
        'IMAGE_CHECKSUM_MISMATCH',
        `Calculated checksum (${calculatedChecksum}) does not match the uploaded checksum payload (${payload.checksum}).`
      );
    }

    // 2. Deduplication check
    const existing = await this.imageRepository.findByChecksum(payload.checksum, payload.washId);
    if (existing) {
      console.log(`[ImageService] Duplicate image detected. Returning existing ImageRecord: ${existing.imageId}`);
      return existing;
    }

    // 3. Upload to object storage (tenant-scoped prefix in prod)
    const storageContext = resolveStorageContext(auth);
    const storageProvider = getStorageProvider(storageContext);
    const storageFile = await storageProvider.uploadFile({
      fileBuffer,
      fileName,
      mimeType: 'image/jpeg',
      outletId: auth.outletId,
      washId: payload.washId,
      imageCategory: payload.imageCategory,
    });

    // 4. Calculate retention expiration (P8.1 — treatment anchor when available)
    const washForRetention = await this.washRepository.findById(payload.washId);
    const createdAt = createTimestamp();
    let retentionExpiry = null;
    if (payload.imageCategory !== 'damage-evidence') {
      retentionExpiry = retentionServiceInstance.computeExpiryForNewImage(washForRetention, createdAt);
    }

    // 5. Create ImageRecord
    const imageRecord: ImageRecord = {
      imageId: 'img-' + uuidv4(),
      tenantId: auth.tenantId,
      organizationId: auth.organizationId,
      outletId: auth.outletId,
      washId: payload.washId,
      customerId: payload.customerId,
      segmentId: payload.segmentId,
      imageCategory: payload.imageCategory,
      storageFileId: storageFile.fileId,
      storageUri: storageFile.storageUri,
      fileSize: storageFile.sizeBytes,
      checksum: payload.checksum,
      retentionExpiry,
      isDeleted: false,
      createdBy: auth.userId,
      createdAt,
      updatedAt: createdAt,
    };

    const created = await this.imageRepository.create(imageRecord);

    // 6. Update WashRecord with the image ID
    const wash = await this.washRepository.findById(payload.washId);
    if (wash) {
      const updatedImageIds = [...(wash.imageIds || []), created.imageId];
      await this.washRepository.update(payload.washId, { imageIds: updatedImageIds });
    }

    const policy = await tenantPolicyServiceInstance.getForAuth(auth);
    if (policy.analyzeBodyEnabled) {
      await aiQueueAdapterInstance.enqueueJob({
        imageId: created.imageId,
        washId: created.washId,
        imageCategory: created.imageCategory,
        storageUri: created.storageUri!,
        segmentId: created.segmentId,
      });
    } else {
      await this.imageRepository.update(created.imageId, {
        processingStatus: 'completed',
        modelVersion: 'stub-body-v1',
        qualitySummary: 'Operator reference only.',
        processingTimestamp: createTimestamp(),
      });
    }

    return created;
  }

  /**
   * Soft deletes an image record.
   *
   * Requirement 12.4: API SHALL support soft-delete of image records.
   * Requirement 12.5: Damage Evidence images CANNOT be deleted.
   */
  async softDeleteImage(imageId: string, auth: AuthContext, ipAddress: string): Promise<ImageRecord> {
    const record = await this.imageRepository.findById(imageId);
    if (!record) {
      throw new AppError(404, 'IMAGE_NOT_FOUND', 'Image record not found.');
    }

    // Restriction check
    if (record.imageCategory === 'damage-evidence') {
      throw new AppError(
        403,
        'RETENTION_PROTECTED',
        'Access denied. Damage Evidence images are retention-protected and cannot be deleted.'
      );
    }

    // Delete in storage provider (tenant-scoped)
    try {
      const objectKey = resolveStorageObjectKey(record);
      const storageContext = resolveStorageContext(auth);
      const storageProvider = getStorageProvider(storageContext);
      await storageProvider.deleteFile(objectKey);
    } catch (err: any) {
      console.warn(`[ImageService] Failed to delete file in StorageProvider: ${err.message}`);
    }

    // Soft delete in repository
    const deleted = await this.imageRepository.softDelete(imageId, auth.userId);

    // Audit the delete action
    await auditServiceInstance.log({
      tenantId: record.tenantId || auth.tenantId,
      organizationId: record.organizationId || auth.organizationId,
      outletId: record.outletId || auth.outletId,
      userId: auth.userId,
      actionType: 'IMAGE_DELETED',
      resourceId: imageId,
      resourceType: 'ImageRecord',
      ipAddress,
    });

    return deleted!;
  }
}
export const imageServiceInstance = new ImageService();
