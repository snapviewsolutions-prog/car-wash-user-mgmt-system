import { ImageRecord } from '@carwash/shared';
import { InMemoryDb, createTimestamp } from '../../repositories/InMemoryDb';
import { isDatabaseEnabled, withPgClient } from '../../db/pgPool';
import { timestampFromDb, dateFromTimestamp } from '../../db/timestamp';

function mapImageRow(row: Record<string, unknown>): ImageRecord {
  return {
    imageId: String(row.image_id),
    tenantId: String(row.tenant_id),
    organizationId: String(row.organization_id),
    outletId: String(row.outlet_id),
    washId: String(row.wash_id),
    customerId: String(row.customer_id),
    capturedBy: row.captured_by ? String(row.captured_by) : undefined,
    deviceId: row.device_id ? String(row.device_id) : undefined,
    imageCategory: row.image_category as ImageRecord['imageCategory'],
    checksum: String(row.checksum),
    storageFileId: row.storage_file_id ? String(row.storage_file_id) : undefined,
    storageUri: row.storage_uri ? String(row.storage_uri) : undefined,
    fileSize: row.file_size != null ? Number(row.file_size) : undefined,
    processingStatus: row.processing_status as ImageRecord['processingStatus'] | undefined,
    retentionExpiry: timestampFromDb(row.retention_expiry as Date | null) ?? null,
    isDeleted: Boolean(row.is_deleted),
    deletedAt: timestampFromDb(row.deleted_at as Date | null),
    deletedBy: row.deleted_by ? String(row.deleted_by) : undefined,
    modelVersion: row.model_version ? String(row.model_version) : undefined,
    processingTimestamp: timestampFromDb(row.processing_timestamp as Date | null),
    confidenceScore: row.confidence_score != null ? Number(row.confidence_score) : undefined,
    processingId: row.processing_id ? String(row.processing_id) : undefined,
    carNumber: row.car_number ? String(row.car_number) : undefined,
    carType: row.car_type ? String(row.car_type) : undefined,
    carColor: row.car_color ? String(row.car_color) : undefined,
    carMakeModel: row.car_make_model ? String(row.car_make_model) : undefined,
    visibleDamage: row.visible_damage ? String(row.visible_damage) : undefined,
    qualitySummary: row.quality_summary ? String(row.quality_summary) : undefined,
    interiorItems: row.interior_items ? String(row.interior_items) : undefined,
    segmentId: row.segment_id ? String(row.segment_id) : undefined,
    createdBy: String(row.created_by),
    createdAt: timestampFromDb(row.created_at as Date)!,
    updatedAt: timestampFromDb(row.updated_at as Date)!,
  };
}

export class ImageRepository {
  async findById(imageId: string): Promise<ImageRecord | null> {
    if (!isDatabaseEnabled()) {
      return InMemoryDb.images.get(imageId) || null;
    }
    const row = await withPgClient(async (c) => {
      const r = await c.query('SELECT * FROM image_records WHERE image_id = $1', [imageId]);
      return r.rows[0] as Record<string, unknown> | undefined;
    });
    return row ? mapImageRow(row) : null;
  }

  async create(record: ImageRecord): Promise<ImageRecord> {
    if (!isDatabaseEnabled()) {
      InMemoryDb.images.set(record.imageId, record);
      return record;
    }
    await withPgClient(async (c) => {
      await c.query(
        `INSERT INTO image_records (
          image_id, tenant_id, organization_id, outlet_id, wash_id, customer_id,
          captured_by, device_id, image_category, checksum, storage_file_id, storage_uri,
          file_size, processing_status, retention_expiry, is_deleted, segment_id,
          created_by, created_at, updated_at
        ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18,$19,$20)`,
        [
          record.imageId,
          record.tenantId,
          record.organizationId,
          record.outletId,
          record.washId,
          record.customerId,
          record.capturedBy ?? null,
          record.deviceId ?? null,
          record.imageCategory,
          record.checksum,
          record.storageFileId ?? null,
          record.storageUri ?? null,
          record.fileSize ?? null,
          record.processingStatus ?? null,
          dateFromTimestamp(record.retentionExpiry),
          record.isDeleted,
          record.segmentId ?? null,
          record.createdBy,
          record.createdAt.toDate(),
          record.updatedAt.toDate(),
        ],
      );
    });
    return record;
  }

  async update(imageId: string, updates: Partial<ImageRecord>): Promise<ImageRecord | null> {
    const record = await this.findById(imageId);
    if (!record) return null;

    const updatedRecord: ImageRecord = {
      ...record,
      ...updates,
      updatedAt: createTimestamp(),
    };

    if (!isDatabaseEnabled()) {
      InMemoryDb.images.set(imageId, updatedRecord);
      return updatedRecord;
    }

    await withPgClient(async (c) => {
      await c.query(
        `UPDATE image_records SET
          processing_status=$2, retention_expiry=$3, is_deleted=$4, deleted_at=$5, deleted_by=$6,
          model_version=$7, processing_timestamp=$8, confidence_score=$9, processing_id=$10,
          car_number=$11, car_type=$12, car_color=$13, car_make_model=$14, visible_damage=$15,
          quality_summary=$16, interior_items=$17, segment_id=$18, storage_uri=$19, updated_at=$20
         WHERE image_id=$1`,
        [
          imageId,
          updatedRecord.processingStatus ?? null,
          dateFromTimestamp(updatedRecord.retentionExpiry),
          updatedRecord.isDeleted,
          dateFromTimestamp(updatedRecord.deletedAt),
          updatedRecord.deletedBy ?? null,
          updatedRecord.modelVersion ?? null,
          dateFromTimestamp(updatedRecord.processingTimestamp),
          updatedRecord.confidenceScore ?? null,
          updatedRecord.processingId ?? null,
          updatedRecord.carNumber ?? null,
          updatedRecord.carType ?? null,
          updatedRecord.carColor ?? null,
          updatedRecord.carMakeModel ?? null,
          updatedRecord.visibleDamage ?? null,
          updatedRecord.qualitySummary ?? null,
          updatedRecord.interiorItems ?? null,
          updatedRecord.segmentId ?? null,
          updatedRecord.storageUri ?? null,
          updatedRecord.updatedAt.toDate(),
        ],
      );
    });
    return updatedRecord;
  }

  async findByWashId(washId: string): Promise<ImageRecord[]> {
    if (!isDatabaseEnabled()) {
      return Array.from(InMemoryDb.images.values()).filter(
        (img) => img.washId === washId && !img.isDeleted,
      );
    }
    const rows = await withPgClient(async (c) => {
      const r = await c.query(
        `SELECT * FROM image_records WHERE wash_id = $1 AND is_deleted = FALSE`,
        [washId],
      );
      return r.rows as Record<string, unknown>[];
    });
    return rows.map(mapImageRow);
  }

  async findByChecksum(checksum: string, washId: string): Promise<ImageRecord | null> {
    if (!isDatabaseEnabled()) {
      for (const img of InMemoryDb.images.values()) {
        if (img.checksum === checksum && img.washId === washId && !img.isDeleted) {
          return img;
        }
      }
      return null;
    }
    const row = await withPgClient(async (c) => {
      const r = await c.query(
        `SELECT * FROM image_records WHERE checksum = $1 AND wash_id = $2 AND is_deleted = FALSE LIMIT 1`,
        [checksum, washId],
      );
      return r.rows[0] as Record<string, unknown> | undefined;
    });
    return row ? mapImageRow(row) : null;
  }

  async findExpiredActive(beforeMs: number): Promise<ImageRecord[]> {
    if (!isDatabaseEnabled()) {
      return Array.from(InMemoryDb.images.values()).filter(
        (img) =>
          !img.isDeleted &&
          img.retentionExpiry !== null &&
          img.retentionExpiry.toMillis() <= beforeMs,
      );
    }
    const rows = await withPgClient(async (c) => {
      const r = await c.query(
        `SELECT * FROM image_records
         WHERE is_deleted = FALSE AND retention_expiry IS NOT NULL AND retention_expiry <= $1`,
        [new Date(beforeMs)],
      );
      return r.rows as Record<string, unknown>[];
    });
    return rows.map(mapImageRow);
  }

  async softDelete(imageId: string, userId: string): Promise<ImageRecord | null> {
    return this.update(imageId, {
      isDeleted: true,
      deletedBy: userId,
      deletedAt: createTimestamp(),
    });
  }
}
export const imageRepositoryInstance = new ImageRepository();
