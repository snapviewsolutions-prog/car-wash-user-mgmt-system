import { retentionDeleteAfterFromTreatment, retentionDeleteAfterFallback } from '../src/retention/retentionClock';
import { createTimestamp } from '../src/repositories/InMemoryDb';

describe('retentionClock (P8.1)', () => {
  it('delete after is treatment_completed_at + 7 days', () => {
    const treatment = createTimestamp(new Date('2026-01-10T12:00:00Z'));
    const deleteAfter = retentionDeleteAfterFromTreatment(treatment);
    expect(deleteAfter.toDate().toISOString()).toBe('2026-01-17T12:00:00.000Z');
  });

  it('fallback uses createdAt + 7 days when no treatment anchor', () => {
    const created = createTimestamp(new Date('2026-02-01T00:00:00Z'));
    const deleteAfter = retentionDeleteAfterFallback(created);
    expect(deleteAfter.toDate().toISOString()).toBe('2026-02-08T00:00:00.000Z');
  });
});
