import { Timestamp } from '@carwash/shared';
import { createTimestamp } from '../repositories/InMemoryDb';

const RETENTION_DAYS_AFTER_TREATMENT = 7;

/** P8.1 — delete after treatment completion + 7d (not createdAt alone). */
export function retentionDeleteAfterFromTreatment(treatmentCompletedAt: Timestamp): Timestamp {
  const d = treatmentCompletedAt.toDate();
  d.setUTCDate(d.getUTCDate() + RETENTION_DAYS_AFTER_TREATMENT);
  return createTimestamp(d);
}

export function retentionDeleteAfterFallback(createdAt: Timestamp): Timestamp {
  const d = createdAt.toDate();
  d.setUTCDate(d.getUTCDate() + RETENTION_DAYS_AFTER_TREATMENT);
  return createTimestamp(d);
}
