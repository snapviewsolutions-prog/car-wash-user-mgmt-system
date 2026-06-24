import { VehicleProfile, VehicleProfileMedia } from '@carwash/shared';
import { InMemoryDb, createTimestamp } from '../../repositories/InMemoryDb';
import { isDatabaseEnabled, withPgClient } from '../../db/pgPool';
import { timestampFromDb } from '../../db/timestamp';

function mapProfileRow(row: Record<string, unknown>): VehicleProfile {
  return {
    profileId: String(row.profile_id),
    customerId: String(row.customer_id),
    tenantId: String(row.tenant_id),
    outletId: String(row.outlet_id),
    plateNormalized: String(row.plate_normalized),
    displayPlate: String(row.display_plate ?? row.plate_normalized),
    vehicleId: row.vehicle_id ? String(row.vehicle_id) : undefined,
    blobPrefix: String(row.blob_prefix),
    createdAt: timestampFromDb(row.created_at as Date)!,
  };
}

function mapMediaRow(row: Record<string, unknown>): VehicleProfileMedia {
  return {
    mediaId: String(row.media_id),
    profileId: String(row.profile_id),
    segmentId: String(row.segment_id),
    storageKey: String(row.storage_key),
    captureOrder: Number(row.capture_order),
    hfJobId: row.hf_job_id ? String(row.hf_job_id) : undefined,
    createdAt: timestampFromDb(row.created_at as Date)!,
  };
}

export class VehicleProfileRepository {
  async findByPlate(customerId: string, plateNormalized: string): Promise<VehicleProfile | null> {
    if (!isDatabaseEnabled()) {
      for (const p of InMemoryDb.vehicleProfiles.values()) {
        if (p.customerId === customerId && p.plateNormalized === plateNormalized) return p;
      }
      return null;
    }
    const row = await withPgClient(async (c) => {
      const r = await c.query(
        `SELECT * FROM vehicle_profiles WHERE customer_id = $1 AND plate_normalized = $2`,
        [customerId, plateNormalized],
      );
      return r.rows[0] as Record<string, unknown> | undefined;
    });
    return row ? mapProfileRow(row) : null;
  }

  async findById(profileId: string): Promise<VehicleProfile | null> {
    if (!isDatabaseEnabled()) {
      return InMemoryDb.vehicleProfiles.get(profileId) ?? null;
    }
    const row = await withPgClient(async (c) => {
      const r = await c.query(`SELECT * FROM vehicle_profiles WHERE profile_id = $1`, [profileId]);
      return r.rows[0] as Record<string, unknown> | undefined;
    });
    return row ? mapProfileRow(row) : null;
  }

  async create(profile: VehicleProfile): Promise<VehicleProfile> {
    if (!isDatabaseEnabled()) {
      InMemoryDb.vehicleProfiles.set(profile.profileId, profile);
      return profile;
    }
    await withPgClient(async (c) => {
      await c.query(
        `INSERT INTO vehicle_profiles (
          profile_id, customer_id, tenant_id, plate_normalized, outlet_id,
          vehicle_id, blob_prefix, display_plate, created_at
        ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)`,
        [
          profile.profileId,
          profile.customerId,
          profile.tenantId,
          profile.plateNormalized,
          profile.outletId,
          profile.vehicleId ?? null,
          profile.blobPrefix,
          profile.displayPlate,
          profile.createdAt.toDate(),
        ],
      );
    });
    return profile;
  }

  async listMedia(profileId: string): Promise<VehicleProfileMedia[]> {
    if (!isDatabaseEnabled()) {
      return Array.from(InMemoryDb.vehicleProfileMedia.values()).filter((m) => m.profileId === profileId);
    }
    const rows = await withPgClient(async (c) => {
      const r = await c.query(
        `SELECT * FROM vehicle_profile_media WHERE profile_id = $1 ORDER BY capture_order`,
        [profileId],
      );
      return r.rows as Record<string, unknown>[];
    });
    return rows.map(mapMediaRow);
  }

  async upsertMedia(media: VehicleProfileMedia): Promise<VehicleProfileMedia> {
    if (!isDatabaseEnabled()) {
      InMemoryDb.vehicleProfileMedia.set(media.mediaId, media);
      return media;
    }
    await withPgClient(async (c) => {
      await c.query(
        `INSERT INTO vehicle_profile_media (media_id, profile_id, segment_id, storage_key, capture_order, hf_job_id, created_at)
         VALUES ($1,$2,$3,$4,$5,$6,$7)
         ON CONFLICT (media_id) DO UPDATE SET storage_key = EXCLUDED.storage_key, hf_job_id = EXCLUDED.hf_job_id`,
        [
          media.mediaId,
          media.profileId,
          media.segmentId,
          media.storageKey,
          media.captureOrder,
          media.hfJobId ?? null,
          media.createdAt.toDate(),
        ],
      );
    });
    return media;
  }
}

export const vehicleProfileRepositoryInstance = new VehicleProfileRepository();
