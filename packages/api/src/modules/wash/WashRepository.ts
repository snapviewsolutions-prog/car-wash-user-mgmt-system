import { WashRecord } from '@carwash/shared';
import { InMemoryDb, createTimestamp } from '../../repositories/InMemoryDb';
import { isDatabaseEnabled, withPgClient } from '../../db/pgPool';
import { timestampFromDb, dateFromTimestamp } from '../../db/timestamp';

function mapWashRow(row: Record<string, unknown>): WashRecord {
  const imageIds = Array.isArray(row.image_ids)
    ? (row.image_ids as string[])
    : typeof row.image_ids === 'string'
      ? (JSON.parse(row.image_ids) as string[])
      : [];

  return {
    washId: String(row.wash_id),
    tenantId: String(row.tenant_id),
    organizationId: String(row.organization_id),
    outletId: String(row.outlet_id),
    vehicleId: String(row.vehicle_id),
    customerId: String(row.customer_id),
    plateNumber: String(row.plate_number),
    vehicleCategory: row.vehicle_category as WashRecord['vehicleCategory'],
    serviceType: row.service_type as WashRecord['serviceType'],
    assignedStaff: String(row.assigned_staff),
    status: row.status as WashRecord['status'],
    price: Number(row.price),
    paymentMethod: row.payment_method as WashRecord['paymentMethod'] | undefined,
    amountPaid: row.amount_paid != null ? Number(row.amount_paid) : undefined,
    startTime: timestampFromDb(row.start_time as Date | null),
    endTime: timestampFromDb(row.end_time as Date | null),
    cancelledAt: timestampFromDb(row.cancelled_at as Date | null),
    deadline: timestampFromDb(row.deadline as Date)!,
    deadlineWarning: Boolean(row.deadline_warning),
    remarks: row.remarks ? String(row.remarks) : undefined,
    notificationSentAt: timestampFromDb(row.notification_sent_at as Date | null),
    notificationOutcome: row.notification_outcome as WashRecord['notificationOutcome'] | undefined,
    imageIds,
    vehicleProfileId: row.vehicle_profile_id ? String(row.vehicle_profile_id) : undefined,
    treatmentCompletedAt: timestampFromDb(row.treatment_completed_at as Date | null),
    createdBy: String(row.created_by),
    createdAt: timestampFromDb(row.created_at as Date)!,
    updatedAt: timestampFromDb(row.updated_at as Date)!,
  };
}

export class WashRepository {
  async findById(washId: string): Promise<WashRecord | null> {
    if (!isDatabaseEnabled()) {
      return InMemoryDb.washes.get(washId) || null;
    }
    const row = await withPgClient(async (c) => {
      const r = await c.query('SELECT * FROM wash_records WHERE wash_id = $1', [washId]);
      return r.rows[0] as Record<string, unknown> | undefined;
    });
    return row ? mapWashRow(row) : null;
  }

  async create(wash: WashRecord): Promise<WashRecord> {
    if (!isDatabaseEnabled()) {
      InMemoryDb.washes.set(wash.washId, wash);
      return wash;
    }
    await withPgClient(async (c) => {
      await c.query(
        `INSERT INTO wash_records (
          wash_id, tenant_id, organization_id, outlet_id, vehicle_id, customer_id,
          plate_number, vehicle_category, service_type, assigned_staff, status, price,
          payment_method, amount_paid, start_time, end_time, cancelled_at, deadline,
          deadline_warning, remarks, notification_sent_at, notification_outcome, image_ids,
          vehicle_profile_id, treatment_completed_at, created_by, created_at, updated_at
        ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18,$19,$20,$21,$22,$23,$24,$25,$26,$27,$28)`,
        [
          wash.washId,
          wash.tenantId,
          wash.organizationId,
          wash.outletId,
          wash.vehicleId,
          wash.customerId,
          wash.plateNumber,
          wash.vehicleCategory,
          wash.serviceType,
          wash.assignedStaff,
          wash.status,
          wash.price,
          wash.paymentMethod ?? null,
          wash.amountPaid ?? null,
          dateFromTimestamp(wash.startTime),
          dateFromTimestamp(wash.endTime),
          dateFromTimestamp(wash.cancelledAt),
          wash.deadline.toDate(),
          wash.deadlineWarning,
          wash.remarks ?? null,
          dateFromTimestamp(wash.notificationSentAt),
          wash.notificationOutcome ?? null,
          JSON.stringify(wash.imageIds),
          wash.vehicleProfileId ?? null,
          dateFromTimestamp(wash.treatmentCompletedAt),
          wash.createdBy,
          wash.createdAt.toDate(),
          wash.updatedAt.toDate(),
        ],
      );
    });
    return wash;
  }

  async update(washId: string, updates: Partial<WashRecord>): Promise<WashRecord | null> {
    const wash = await this.findById(washId);
    if (!wash) return null;

    const updatedWash: WashRecord = {
      ...wash,
      ...updates,
      updatedAt: createTimestamp(),
    };

    if (!isDatabaseEnabled()) {
      InMemoryDb.washes.set(washId, updatedWash);
      return updatedWash;
    }

    await withPgClient(async (c) => {
      await c.query(
        `UPDATE wash_records SET
          status=$2, price=$3, payment_method=$4, amount_paid=$5, start_time=$6, end_time=$7,
          cancelled_at=$8, deadline=$9, deadline_warning=$10, remarks=$11,
          notification_sent_at=$12, notification_outcome=$13, image_ids=$14,
          vehicle_profile_id=$15, treatment_completed_at=$16, updated_at=$17
         WHERE wash_id=$1`,
        [
          washId,
          updatedWash.status,
          updatedWash.price,
          updatedWash.paymentMethod ?? null,
          updatedWash.amountPaid ?? null,
          dateFromTimestamp(updatedWash.startTime),
          dateFromTimestamp(updatedWash.endTime),
          dateFromTimestamp(updatedWash.cancelledAt),
          updatedWash.deadline.toDate(),
          updatedWash.deadlineWarning,
          updatedWash.remarks ?? null,
          dateFromTimestamp(updatedWash.notificationSentAt),
          updatedWash.notificationOutcome ?? null,
          JSON.stringify(updatedWash.imageIds),
          updatedWash.vehicleProfileId ?? null,
          dateFromTimestamp(updatedWash.treatmentCompletedAt),
          updatedWash.updatedAt.toDate(),
        ],
      );
    });
    return updatedWash;
  }

  async findQueue(
    outletId: string,
    pagination: { page: number; pageSize: number },
  ): Promise<{ data: WashRecord[]; totalCount: number }> {
    if (!isDatabaseEnabled()) {
      const list = Array.from(InMemoryDb.washes.values()).filter(
        (w) => w.outletId === outletId && (w.status === 'Pending' || w.status === 'In-Progress'),
      );
      list.sort((a, b) => a.deadline.toMillis() - b.deadline.toMillis());
      const totalCount = list.length;
      const startIndex = (pagination.page - 1) * pagination.pageSize;
      return { data: list.slice(startIndex, startIndex + pagination.pageSize), totalCount };
    }

    const { rows, totalCount } = await withPgClient(async (c) => {
      const countR = await c.query(
        `SELECT COUNT(*)::int AS c FROM wash_records
         WHERE outlet_id = $1 AND status IN ('Pending', 'In-Progress')`,
        [outletId],
      );
      const total = Number(countR.rows[0]?.c ?? 0);
      const offset = (pagination.page - 1) * pagination.pageSize;
      const r = await c.query(
        `SELECT * FROM wash_records
         WHERE outlet_id = $1 AND status IN ('Pending', 'In-Progress')
         ORDER BY deadline ASC
         LIMIT $2 OFFSET $3`,
        [outletId, pagination.pageSize, offset],
      );
      return { rows: r.rows as Record<string, unknown>[], totalCount: total };
    });

    return { data: rows.map(mapWashRow), totalCount };
  }
}

export const washRepositoryInstance = new WashRepository();
