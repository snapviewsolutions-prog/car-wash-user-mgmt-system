import { v4 as uuidv4 } from 'uuid';
import { ImageRecord, RetentionJob, WashRecord } from '@carwash/shared';
import { ImageRepository } from '../image/ImageRepository';
import { WashRepository } from '../wash/WashRepository';
import { getStorageProvider } from '../../adapters/storage';
import { resolveStorageObjectKey } from '../../adapters/storage/storageKey';
import { auditServiceInstance } from '../audit/AuditService';
import { createTimestamp, InMemoryDb } from '../../repositories/InMemoryDb';
import { isDatabaseEnabled, withPgClient } from '../../db/pgPool';
import {
  retentionDeleteAfterFromTreatment,
  retentionDeleteAfterFallback,
} from '../../retention/retentionClock';

export class RetentionService {
  private imageRepository = new ImageRepository();
  private washRepository = new WashRepository();

  /**
   * P8.1 — schedule deletes from treatment_completed_at + 7d for wash-linked images.
   */
  async scheduleRetentionForWash(wash: WashRecord): Promise<number> {
    const anchor = wash.treatmentCompletedAt ?? wash.endTime ?? wash.updatedAt;
    if (!anchor) return 0;

    const deleteAfter = retentionDeleteAfterFromTreatment(anchor);
    const images = await this.imageRepository.findByWashId(wash.washId);
    let scheduled = 0;

    for (const img of images) {
      if (img.imageCategory === 'damage-evidence') continue;
      await this.imageRepository.update(img.imageId, { retentionExpiry: deleteAfter });
      await this.enqueueJob(img, deleteAfter, wash.washId);
      scheduled++;
    }
    return scheduled;
  }

  private async enqueueJob(img: ImageRecord, deleteAfter: ReturnType<typeof createTimestamp>, washId: string): Promise<void> {
    const job: RetentionJob = {
      jobId: `rjob-${uuidv4()}`,
      resourceType: 'ImageRecord',
      storageKey: img.storageFileId ?? img.imageId,
      deleteAfterUtc: deleteAfter,
      createdAt: createTimestamp(),
    };

    if (!isDatabaseEnabled()) {
      InMemoryDb.retentionJobs.set(job.jobId, job);
      return;
    }

    await withPgClient(async (c) => {
      await c.query(
        `INSERT INTO retention_jobs (job_id, resource_type, storage_key, delete_after_utc, wash_id, image_id, processed, created_at)
         VALUES ($1,$2,$3,$4,$5,$6,FALSE,NOW())`,
        [job.jobId, job.resourceType, job.storageKey, deleteAfter.toDate(), washId, img.imageId],
      );
    });
  }

  /**
   * P8.3 — nightly / on-demand reconcile of due retention jobs.
   */
  async processExpiredImages(): Promise<{ archivedCount: number }> {
    const nowMs = Date.now();
    let archivedCount = 0;

    const activeImages = await this.imageRepository.findExpiredActive(nowMs);

    for (const record of activeImages) {
      try {
        let objectKey: string;
        try {
          objectKey = resolveStorageObjectKey(record);
        } catch {
          console.warn(`[RetentionService] Image ${record.imageId} has no resolvable storage key, skipping.`);
          continue;
        }

        const storageProvider = getStorageProvider();
        await storageProvider.deleteFile(objectKey);

        await this.imageRepository.update(record.imageId, {
          isDeleted: true,
          deletedBy: 'SYSTEM',
          deletedAt: createTimestamp(),
        });

        await auditServiceInstance.log({
          tenantId: record.tenantId || 'GLOBAL',
          organizationId: record.organizationId || 'GLOBAL',
          outletId: record.outletId || 'GLOBAL',
          userId: 'SYSTEM',
          actionType: 'RETENTION_DELETED',
          resourceId: record.imageId,
          resourceType: 'ImageRecord',
          ipAddress: '127.0.0.1',
        });

        archivedCount++;
      } catch (err: unknown) {
        const msg = err instanceof Error ? err.message : String(err);
        console.error(`[RetentionService] Failed to archive image ${record.imageId}: ${msg}`);
      }
    }

    return { archivedCount };
  }

  /** Recompute retention for washes with treatment anchor but images not yet scheduled. */
  async reconcileOrphans(): Promise<number> {
    let fixed = 0;

    if (!isDatabaseEnabled()) {
      for (const wash of Array.from(InMemoryDb.washes.values())) {
        if (!wash.treatmentCompletedAt) continue;
        fixed += await this.scheduleRetentionForWash(wash);
      }
      return fixed;
    }

    const washIds = await withPgClient(async (c) => {
      const r = await c.query(
        `SELECT wash_id FROM wash_records WHERE treatment_completed_at IS NOT NULL`,
      );
      return r.rows.map((row) => String(row.wash_id));
    });

    for (const washId of washIds) {
      const wash = await this.washRepository.findById(washId);
      if (wash?.treatmentCompletedAt) {
        fixed += await this.scheduleRetentionForWash(wash);
      }
    }
    return fixed;
  }

  computeExpiryForNewImage(wash: WashRecord | null, createdAt = createTimestamp()) {
    if (wash?.treatmentCompletedAt) {
      return retentionDeleteAfterFromTreatment(wash.treatmentCompletedAt);
    }
    return retentionDeleteAfterFallback(createdAt);
  }
}
export const retentionServiceInstance = new RetentionService();
