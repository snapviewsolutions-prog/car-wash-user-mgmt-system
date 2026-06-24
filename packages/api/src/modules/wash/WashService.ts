import {
  WashRecord,
  WashStatus,
  PaymentMethod,
  VALID_TRANSITIONS,
  VehicleCategory,
  ServiceType,
  PaginatedResponse,
  Customer,
  type WashImageSummary,
} from '@carwash/shared';
import { ImageRepository } from '../image/ImageRepository';
import { v4 as uuidv4 } from 'uuid';
import { WashRepository } from './WashRepository';
import { PricingService } from '../pricing/PricingService';
import { CustomerRepository } from '../customer/CustomerRepository';
import { VehicleRepository } from '../customer/VehicleRepository';
import { auditServiceInstance } from '../audit/AuditService';
import { AppError } from '../../shared/errors';
import { createTimestamp } from '../../repositories/InMemoryDb';
import { AuthContext } from '../../middleware/authGuard';
import { formatPaginatedResponse } from '../../shared/utils';
import { retentionServiceInstance } from '../retention/RetentionService';
import { notificationServiceInstance } from '../notification/NotificationService';

export type QueueWashRow = WashRecord & { customerPhone?: string };

const WALKIN_PHONE_SENTINEL = '9000000000';

export type WashDetailResponse = WashRecord & { images: WashImageSummary[] };

export class WashService {
  private washRepository = new WashRepository();
  private pricingService = new PricingService();
  private customerRepository = new CustomerRepository();
  private vehicleRepository = new VehicleRepository();
  private imageRepository = new ImageRepository();

  async createWash(
    payload: {
      plateNumber: string;
      vehicleCategory: VehicleCategory;
      serviceType: ServiceType;
      customerName?: string;
      customerPhone?: string;
      remarks?: string;
      deliveryDeadlineTime?: string;
    },
    auth: AuthContext,
  ): Promise<WashRecord> {
    const walkInPhone =
      payload.customerPhone && /^[0-9]{10}$/.test(payload.customerPhone) ? payload.customerPhone : WALKIN_PHONE_SENTINEL;
    const walkInName = payload.customerName?.trim() || 'Walk-in';

    let vehicle = await this.vehicleRepository.findByPlate(payload.plateNumber);
    let customerId = '';

    if (!vehicle) {
      let cust = await this.customerRepository.findByPhoneAndOutlet(walkInPhone, auth.outletId);
      if (cust) {
        customerId = cust.customerId;
        if (walkInName !== 'Walk-in') {
          await this.customerRepository.update(customerId, { name: walkInName });
        }
      } else {
        customerId = 'cust-' + uuidv4();
        const newCustomer: Customer = {
          customerId,
          tenantId: auth.tenantId,
          organizationId: auth.organizationId,
          outletId: auth.outletId,
          name: walkInName,
          phone: walkInPhone,
          consentFlags: {
            marketingConsent: true,
            dataRetentionConsent: true,
            updatedAt: createTimestamp(),
          },
          isAnonymised: false,
          createdBy: auth.userId,
          createdAt: createTimestamp(),
          updatedAt: createTimestamp(),
        };
        cust = await this.customerRepository.create(newCustomer);
      }

      vehicle = {
        vehicleId: 'veh-' + uuidv4(),
        customerId: cust.customerId,
        tenantId: auth.tenantId,
        organizationId: auth.organizationId,
        outletId: auth.outletId,
        plateNumber: payload.plateNumber,
        category: payload.vehicleCategory,
        createdBy: auth.userId,
        createdAt: createTimestamp(),
        updatedAt: createTimestamp(),
      };
      await this.vehicleRepository.create(vehicle);
    } else {
      customerId = vehicle.customerId;
      await this.vehicleRepository.update(vehicle.vehicleId, {
        category: payload.vehicleCategory,
      });

      const existing = await this.customerRepository.findById(customerId);
      if (existing) {
        if (walkInName !== 'Walk-in') {
          await this.customerRepository.update(customerId, { name: walkInName });
        }
      }
    }

    const price = await this.pricingService.resolvePrice(auth.outletId, payload.vehicleCategory, payload.serviceType);

    const now = new Date();
    let deadlineDate: Date;

    if (payload.deliveryDeadlineTime?.trim()) {
      const m = /^([01]?[0-9]|2[0-3]):([0-5][0-9])$/.exec(payload.deliveryDeadlineTime.trim());
      if (!m) {
        throw new AppError(422, 'INVALID_DEADLINE_TIME', 'deliveryDeadlineTime must be HH:mm (24h).');
      }
      const hh = parseInt(m[1], 10);
      const mm = parseInt(m[2], 10);
      deadlineDate = new Date(now);
      deadlineDate.setHours(hh, mm, 0, 0);
      if (deadlineDate.getTime() <= now.getTime()) {
        deadlineDate.setDate(deadlineDate.getDate() + 1);
      }
    } else {
      deadlineDate = new Date(now.getTime() + 45 * 60 * 1000);
    }

    const wash: WashRecord = {
      washId: 'wash-' + uuidv4(),
      vehicleId: vehicle!.vehicleId,
      customerId,
      plateNumber: payload.plateNumber,
      vehicleCategory: payload.vehicleCategory,
      serviceType: payload.serviceType,
      assignedStaff: auth.userId,
      status: 'Pending',
      price,
      imageIds: [],
      deadline: createTimestamp(deadlineDate),
      deadlineWarning: false,
      remarks: payload.remarks,
      tenantId: auth.tenantId,
      organizationId: auth.organizationId,
      outletId: auth.outletId,
      createdBy: auth.userId,
      createdAt: createTimestamp(now),
      updatedAt: createTimestamp(now),
    };

    return this.washRepository.create(wash);
  }

  async patchRemarks(washId: string, remarks: string, auth: AuthContext): Promise<WashRecord> {
    const wash = await this.washRepository.findById(washId);
    if (!wash) throw new AppError(404, 'WASH_RECORD_NOT_FOUND', 'Wash record not found.');
    if (wash.tenantId !== auth.tenantId || wash.outletId !== auth.outletId) {
      throw new AppError(403, 'ISOLATION_VIOLATION', 'Wash belongs to another outlet.');
    }
    const updated = await this.washRepository.update(washId, { remarks });
    return updated!;
  }

  async transitionStatus(
    washId: string,
    targetStatus: WashStatus,
    payment: { paymentMethod?: PaymentMethod; amountPaid?: number } | undefined,
    remarks: string | undefined,
    auth: AuthContext,
    ipAddress: string,
  ): Promise<WashRecord> {
    const wash = await this.washRepository.findById(washId);
    if (!wash) {
      throw new AppError(404, 'WASH_RECORD_NOT_FOUND', 'Wash record not found.');
    }

    const allowed = VALID_TRANSITIONS[wash.status];
    if (!allowed || !allowed.includes(targetStatus)) {
      throw new AppError(
        409,
        'WASH_INVALID_TRANSITION',
        `Cannot transition wash status from ${wash.status} to ${targetStatus}.`,
      );
    }

    const updates: Partial<WashRecord> = {
      status: targetStatus,
    };

    if (remarks !== undefined) {
      updates.remarks = remarks;
    }

    if (targetStatus === 'In-Progress') {
      updates.startTime = createTimestamp();
    } else if (targetStatus === 'Completed') {
      if (!payment || !payment.paymentMethod || payment.amountPaid === undefined) {
        throw new AppError(422, 'PAYMENT_REQUIRED', 'Payment method and amount paid are required to complete a wash.');
      }
      if (payment.paymentMethod !== 'Cash' && payment.paymentMethod !== 'UPI') {
        throw new AppError(
          422,
          'INVALID_PAYMENT_METHOD',
          `Payment method '${payment.paymentMethod}' is not accepted. Only Cash or UPI are accepted.`,
        );
      }
      const completedAt = createTimestamp();
      updates.endTime = completedAt;
      updates.treatmentCompletedAt = completedAt;
      updates.paymentMethod = payment.paymentMethod;
      updates.amountPaid = payment.amountPaid;
    } else if (targetStatus === 'Cancelled') {
      updates.cancelledAt = createTimestamp();
      await auditServiceInstance.log({
        tenantId: wash.tenantId,
        organizationId: wash.organizationId,
        outletId: wash.outletId,
        userId: auth.userId,
        actionType: 'WASH_CANCELLED',
        resourceId: washId,
        resourceType: 'WashRecord',
        ipAddress,
      });
    }

    const updated = await this.washRepository.update(washId, updates);

    if (targetStatus === 'Completed' && updated) {
      await retentionServiceInstance.scheduleRetentionForWash(updated);
      await notificationServiceInstance.onWashCompleted(updated, auth.userId, ipAddress);
    }

    return updated!;
  }

  async getQueue(
    outletId: string,
    pagination: { page: number; pageSize: number },
  ): Promise<PaginatedResponse<QueueWashRow>> {
    const page = pagination.page || 1;
    const pageSize = Math.min(pagination.pageSize || 50, 200);

    const { data, totalCount } = await this.washRepository.findQueue(outletId, { page, pageSize });
    const nowMs = Date.now();

    const enrichedData: QueueWashRow[] = await Promise.all(
      data.map(async (wash) => {
        let deadlineWarning = false;
        if (wash.status === 'Pending') {
          const diffMs = wash.deadline.toMillis() - nowMs;
          if (diffMs > 0 && diffMs <= 15 * 60 * 1000) {
            deadlineWarning = true;
          }
        }

        let customerPhone: string | undefined;
        const customer = await this.customerRepository.findById(wash.customerId);
        if (
          customer &&
          !customer.isAnonymised &&
          /^[0-9]{10}$/.test(customer.phone) &&
          customer.phone !== WALKIN_PHONE_SENTINEL &&
          customer.phone !== '0000000000'
        ) {
          customerPhone = customer.phone;
        }

        return {
          ...wash,
          deadlineWarning,
          customerPhone,
        };
      }),
    );

    return formatPaginatedResponse(enrichedData, page, pageSize, totalCount);
  }

  async getWashDetail(washId: string, auth: AuthContext): Promise<WashDetailResponse> {
    const wash = await this.washRepository.findById(washId);
    if (!wash) {
      throw new AppError(404, 'WASH_NOT_FOUND', 'Wash record not found.');
    }
    if (wash.tenantId !== auth.tenantId) {
      throw new AppError(403, 'TENANT_ISOLATION', 'Access denied for this wash.');
    }

    const records = await this.imageRepository.findByWashId(washId);
    const images: WashImageSummary[] = records
      .filter((img) => !img.isDeleted)
      .map((img) => ({
        imageId: img.imageId,
        segmentId: img.segmentId,
        imageCategory: img.imageCategory,
        storageUri: img.storageUri,
        checksum: img.checksum,
        processingStatus: img.processingStatus,
        createdAt: img.createdAt,
      }));

    return { ...wash, images };
  }
}
export const washServiceInstance = new WashService();
