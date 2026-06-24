import { v4 as uuidv4 } from 'uuid';
import {
  VehicleProfile,
  VehicleProfileMedia,
  normalizePlateKey,
  VEHICLE_SEGMENT_IDS,
  type VehicleSegmentId,
} from '@carwash/shared';
import { VehicleProfileRepository } from './VehicleProfileRepository';
import { resolveStorageContext } from '../../services/storageContext';
import { AuthContext } from '../../middleware/authGuard';
import { AppError } from '../../shared/errors';
import { createTimestamp } from '../../repositories/InMemoryDb';
import { auditServiceInstance } from '../audit/AuditService';
import { ImageRepository } from '../image/ImageRepository';

export class VehicleProfileService {
  private repo = new VehicleProfileRepository();
  private imageRepository = new ImageRepository();

  async getByPlate(
    plateNumber: string,
    auth: AuthContext,
    customerIdOverride?: string,
  ): Promise<{ profile: VehicleProfile | null; media: VehicleProfileMedia[]; thumbnails: { segmentId: string; imageId?: string }[] }> {
    const customerId = customerIdOverride ?? auth.customerId;
    if (!customerId) {
      throw new AppError(403, 'CUSTOMER_SCOPE_REQUIRED', 'customer_id required for vehicle profile lookup.');
    }
    const normalized = normalizePlateKey(plateNumber);
    const profile = await this.repo.findByPlate(customerId, normalized);
    if (!profile) {
      return { profile: null, media: [], thumbnails: [] };
    }
    const media = await this.repo.listMedia(profile.profileId);
    const thumbnails = VEHICLE_SEGMENT_IDS.map((segmentId) => {
      const m = media.find((x) => x.segmentId === segmentId);
      return { segmentId, storageKey: m?.storageKey };
    });
    return { profile, media, thumbnails };
  }

  async createPlaceholder(
    plateNumber: string,
    auth: AuthContext,
    customerIdOverride?: string,
  ): Promise<VehicleProfile> {
    const customerId = customerIdOverride ?? auth.customerId;
    if (!customerId) {
      throw new AppError(403, 'CUSTOMER_SCOPE_REQUIRED', 'customer_id required to create vehicle profile.');
    }
    const plateNormalized = normalizePlateKey(plateNumber);
    const existing = await this.repo.findByPlate(customerId, plateNormalized);
    if (existing) return existing;

    const ctx = resolveStorageContext(auth, customerId);
    const blobPrefix = `${ctx.keyPrefix}/vehicles/${plateNormalized}/`;

    const profile: VehicleProfile = {
      profileId: `vprof-${uuidv4()}`,
      customerId,
      tenantId: auth.tenantId,
      outletId: auth.outletId,
      plateNormalized,
      displayPlate: plateNumber.toUpperCase(),
      blobPrefix,
      createdAt: createTimestamp(),
    };

    const created = await this.repo.create(profile);
    await auditServiceInstance.log({
      tenantId: auth.tenantId,
      organizationId: auth.organizationId,
      outletId: auth.outletId,
      userId: auth.userId,
      actionType: 'VEHICLE_PROFILE_CREATED',
      resourceId: created.profileId,
      resourceType: 'VehicleProfile',
      ipAddress: '0.0.0.0',
      metadata: { plateNormalized },
    });
    return created;
  }

  async segmentStatusForWash(washId: string): Promise<Record<VehicleSegmentId, boolean>> {
    const images = await this.imageRepository.findByWashId(washId);
    const out = {} as Record<VehicleSegmentId, boolean>;
    for (const id of VEHICLE_SEGMENT_IDS) {
      out[id] = images.some((img) => img.segmentId === id && !img.isDeleted);
    }
    return out;
  }
}

export const vehicleProfileServiceInstance = new VehicleProfileService();
