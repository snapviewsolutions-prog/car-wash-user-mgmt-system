import { v4 as uuidv4 } from 'uuid';
import { WashRecord, NotificationAttempt } from '@carwash/shared';
import { MessagingAdapter } from '../../adapters/messaging/MessagingAdapter';
import { resolveMessagingProvider } from '../../adapters/messaging/messagingConfig';
import { customerRepositoryInstance } from '../customer/CustomerRepository';
import { washRepositoryInstance } from '../wash/WashRepository';
import { NotificationAttemptRepository } from './NotificationAttemptRepository';
import { auditServiceInstance } from '../audit/AuditService';
import { createTimestamp } from '../../repositories/InMemoryDb';
import { AppError } from '../../shared/errors';

const WALKIN_PHONE_SENTINEL = '9000000000';
const NOTIFY_COOLDOWN_MS = parseInt(process.env.NOTIFICATION_COOLDOWN_MS || '300000', 10);

/** P7.2 — supervisor failover tasks when messaging provider fails. */
export interface SupervisorCallbackTask {
  taskId: string;
  washId: string;
  plateNumber: string;
  customerPhone: string;
  reason: string;
  createdAt: string;
}

const supervisorCallbackQueue: SupervisorCallbackTask[] = [];

export class NotificationService {
  private messagingAdapter = new MessagingAdapter();
  private customerRepository = customerRepositoryInstance;
  private washRepository = washRepositoryInstance;
  private attempts = new NotificationAttemptRepository();

  listSupervisorCallbacks(): SupervisorCallbackTask[] {
    return [...supervisorCallbackQueue];
  }

  async sendWashReadyNotification(wash: WashRecord): Promise<void> {
    await this.deliverForWash(wash, wash.assignedStaff || 'SYSTEM', '127.0.0.1');
  }

  /**
   * P7.3 — auto trigger on Completed with configurable cooldown.
   */
  async onWashCompleted(wash: WashRecord, actingUserId: string, ipAddress: string): Promise<void> {
    if (wash.status !== 'Completed') return;
    const last = wash.notificationSentAt?.toMillis() ?? 0;
    if (Date.now() - last < NOTIFY_COOLDOWN_MS) return;
    await this.deliverForWash(wash, actingUserId, ipAddress);
  }

  async notifyNow(
    washId: string,
    actingUserId: string,
    outletId: string,
    ipAddress: string,
  ): Promise<WashRecord> {
    const wash = await this.washRepository.findById(washId);
    if (!wash) {
      throw new AppError(404, 'WASH_RECORD_NOT_FOUND', 'Wash record not found.');
    }
    if (wash.outletId !== outletId) {
      throw new AppError(403, 'ISOLATION_VIOLATION', 'Wash belongs to another outlet.');
    }
    if (wash.status !== 'In-Progress' && wash.status !== 'Completed') {
      throw new AppError(
        422,
        'NOTIFICATION_INVALID_STATUS',
        'Notifications may only be sent for In-Progress or Completed washes.',
      );
    }
    await this.deliverForWash(wash, actingUserId, ipAddress);
    const updated = await this.washRepository.findById(washId);
    return updated!;
  }

  async handleDeliveryWebhook(payload: {
    attemptId: string;
    status: NotificationAttempt['status'];
    providerMessageId?: string;
  }): Promise<void> {
    await this.attempts.updateStatus(payload.attemptId, payload.status, payload.providerMessageId);
  }

  private async deliverForWash(wash: WashRecord, actingUserId: string, ipAddress: string): Promise<void> {
    const customer = await this.customerRepository.findById(wash.customerId);

    const attemptId = `natt-${uuidv4()}`;
    const provider = resolveMessagingProvider();
    const channel: NotificationAttempt['channel'] = provider === 'whatsapp' ? 'whatsapp' : 'sms';

    const invalidPhone =
      !customer ||
      customer.isAnonymised ||
      !customer.phone ||
      customer.phone === '0000000000' ||
      customer.phone === WALKIN_PHONE_SENTINEL;

    if (invalidPhone) {
      supervisorCallbackQueue.push({
        taskId: `scb-${uuidv4()}`,
        washId: wash.washId,
        plateNumber: wash.plateNumber,
        customerPhone: customer?.phone ?? 'unknown',
        reason: 'invalid_or_missing_phone',
        createdAt: new Date().toISOString(),
      });
      await this.recordAttempt({
        attemptId,
        washId: wash.washId,
        channel: 'supervisor_callback',
        status: 'failed',
        createdAt: createTimestamp(),
      });
      return;
    }

    const message = `Hi ${customer.name}, your vehicle (${wash.plateNumber}) is ready for pickup. Thank you for choosing our car spa.`;

    await this.recordAttempt({
      attemptId,
      washId: wash.washId,
      channel,
      status: 'queued',
      createdAt: createTimestamp(),
    });

    try {
      const result = await this.messagingAdapter.sendMessage(customer.phone, message);
      await this.attempts.updateStatus(attemptId, 'sent', result.providerMessageId);
      await this.washRepository.update(wash.washId, {
        notificationSentAt: createTimestamp(),
        notificationOutcome: 'success',
      });
    } catch (err: unknown) {
      const msg = err instanceof Error ? err.message : 'Unknown error';
      await this.attempts.updateStatus(attemptId, 'failed');
      supervisorCallbackQueue.push({
        taskId: `scb-${uuidv4()}`,
        washId: wash.washId,
        plateNumber: wash.plateNumber,
        customerPhone: customer.phone,
        reason: `provider_error: ${msg}`,
        createdAt: new Date().toISOString(),
      });

      await auditServiceInstance.log({
        tenantId: wash.tenantId,
        organizationId: wash.organizationId,
        outletId: wash.outletId,
        userId: actingUserId,
        actionType: 'NOTIFICATION_FAILED',
        resourceId: wash.washId,
        resourceType: 'WashRecord',
        ipAddress,
        metadata: { error: msg, attemptId },
      });

      await this.washRepository.update(wash.washId, {
        notificationSentAt: createTimestamp(),
        notificationOutcome: 'failed',
      });
    }
  }

  private async recordAttempt(attempt: NotificationAttempt): Promise<void> {
    await this.attempts.create(attempt);
  }
}
export const notificationServiceInstance = new NotificationService();
