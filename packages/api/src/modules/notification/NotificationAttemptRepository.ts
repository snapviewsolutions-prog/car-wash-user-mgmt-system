import { NotificationAttempt } from '@carwash/shared';
import { InMemoryDb } from '../../repositories/InMemoryDb';
import { isDatabaseEnabled, withPgClient } from '../../db/pgPool';
import { timestampFromDb } from '../../db/timestamp';

function mapRow(row: Record<string, unknown>): NotificationAttempt {
  return {
    attemptId: String(row.attempt_id),
    washId: String(row.wash_id),
    channel: row.channel as NotificationAttempt['channel'],
    providerMessageId: row.provider_message_id ? String(row.provider_message_id) : undefined,
    status: row.status as NotificationAttempt['status'],
    createdAt: timestampFromDb(row.created_at as Date)!,
  };
}

export class NotificationAttemptRepository {
  async create(attempt: NotificationAttempt): Promise<NotificationAttempt> {
    if (!isDatabaseEnabled()) {
      InMemoryDb.notificationAttempts.set(attempt.attemptId, attempt);
      return attempt;
    }
    await withPgClient(async (c) => {
      await c.query(
        `INSERT INTO notification_attempts (attempt_id, wash_id, channel, provider_message_id, status, created_at)
         VALUES ($1,$2,$3,$4,$5,$6)`,
        [
          attempt.attemptId,
          attempt.washId,
          attempt.channel,
          attempt.providerMessageId ?? null,
          attempt.status,
          attempt.createdAt.toDate(),
        ],
      );
    });
    return attempt;
  }

  async updateStatus(
    attemptId: string,
    status: NotificationAttempt['status'],
    providerMessageId?: string,
  ): Promise<void> {
    if (!isDatabaseEnabled()) {
      const a = InMemoryDb.notificationAttempts.get(attemptId);
      if (a) {
        a.status = status;
        if (providerMessageId) a.providerMessageId = providerMessageId;
        InMemoryDb.notificationAttempts.set(attemptId, a);
      }
      return;
    }
    await withPgClient(async (c) => {
      await c.query(
        `UPDATE notification_attempts SET status = $2, provider_message_id = COALESCE($3, provider_message_id) WHERE attempt_id = $1`,
        [attemptId, status, providerMessageId ?? null],
      );
    });
  }
}

export const notificationAttemptRepositoryInstance = new NotificationAttemptRepository();
