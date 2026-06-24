import { randomUUID } from 'crypto';
import { createHash } from 'crypto';
import { InMemoryDb } from '../../repositories/InMemoryDb';
import { isDatabaseEnabled, withPgClient } from '../../db/pgPool';

export interface DeviceEnrollment {
  enrollmentId: string;
  customerId: string;
  tenantId: string;
  deviceFingerprintHash: string;
  biometricEnabled: boolean;
  enrolledAt: Date;
  userId?: string;
}

const memoryEnrollments = new Map<string, DeviceEnrollment>();

export function hashDeviceFingerprint(raw: string): string {
  return createHash('sha256').update(raw.trim()).digest('hex');
}

export class DeviceEnrollmentRepository {
  async findByCustomerAndFingerprint(
    customerId: string,
    deviceFingerprintHash: string,
  ): Promise<DeviceEnrollment | null> {
    if (!isDatabaseEnabled()) {
      for (const e of memoryEnrollments.values()) {
        if (e.customerId === customerId && e.deviceFingerprintHash === deviceFingerprintHash) return e;
      }
      return null;
    }
    const row = await withPgClient(async (c) => {
      const r = await c.query(
        'SELECT * FROM device_enrollments WHERE customer_id = $1 AND device_fingerprint_hash = $2',
        [customerId, deviceFingerprintHash],
      );
      return r.rows[0] as Record<string, unknown> | undefined;
    });
    return row ? this.mapRow(row) : null;
  }

  async create(input: Omit<DeviceEnrollment, 'enrollmentId' | 'enrolledAt'>): Promise<DeviceEnrollment> {
    const record: DeviceEnrollment = {
      enrollmentId: randomUUID(),
      enrolledAt: new Date(),
      ...input,
    };

    if (!isDatabaseEnabled()) {
      memoryEnrollments.set(record.enrollmentId, record);
      return record;
    }

    await withPgClient(async (c) => {
      await c.query(
        `INSERT INTO device_enrollments
          (enrollment_id, customer_id, tenant_id, device_fingerprint_hash, biometric_enabled, enrolled_at, user_id)
         VALUES ($1,$2,$3,$4,$5,$6,$7)`,
        [
          record.enrollmentId,
          record.customerId,
          record.tenantId,
          record.deviceFingerprintHash,
          record.biometricEnabled,
          record.enrolledAt,
          record.userId ?? null,
        ],
      );
    });
    return record;
  }

  /** Test helper */
  clearMemory(): void {
    memoryEnrollments.clear();
    void InMemoryDb;
  }

  private mapRow(row: Record<string, unknown>): DeviceEnrollment {
    return {
      enrollmentId: String(row.enrollment_id),
      customerId: String(row.customer_id),
      tenantId: String(row.tenant_id),
      deviceFingerprintHash: String(row.device_fingerprint_hash),
      biometricEnabled: Boolean(row.biometric_enabled),
      enrolledAt: row.enrolled_at instanceof Date ? row.enrolled_at : new Date(String(row.enrolled_at)),
      userId: row.user_id ? String(row.user_id) : undefined,
    };
  }
}

export const deviceEnrollmentRepository = new DeviceEnrollmentRepository();
