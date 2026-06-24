import { randomUUID } from 'crypto';
import { Customer } from '@carwash/shared';
import { AppError } from '../../shared/errors';
import { CustomerRepository } from '../customer/CustomerRepository';
import { createTimestamp } from '../../repositories/InMemoryDb';
import { auditServiceInstance } from '../audit/AuditService';
import {
  DeviceEnrollmentRepository,
  hashDeviceFingerprint,
} from '../enrollment/DeviceEnrollmentRepository';

export class TenancyService {
  private customers = new CustomerRepository();
  private enrollments = new DeviceEnrollmentRepository();

  /**
   * P4.2 — IT admin bootstrap: create tenant customer row + optional device enrollment hook.
   */
  async bootstrapTenant(input: {
    customerId: string;
    tenantId: string;
    organizationId: string;
    outletId: string;
    displayName: string;
    contactPhone: string;
    actorUserId: string;
    ipAddress: string;
  }): Promise<Customer> {
    const existing = await this.customers.findById(input.customerId);
    if (existing) {
      return existing;
    }

    const now = createTimestamp();
    const customer: Customer = {
      customerId: input.customerId,
      tenantId: input.tenantId,
      organizationId: input.organizationId,
      outletId: input.outletId,
      name: input.displayName,
      phone: input.contactPhone,
      consentFlags: {
        marketingConsent: false,
        dataRetentionConsent: true,
        updatedAt: now,
      },
      isAnonymised: false,
      createdBy: input.actorUserId,
      createdAt: now,
      updatedAt: now,
    };

    const created = await this.customers.create(customer);

    await auditServiceInstance.log({
      tenantId: input.tenantId,
      organizationId: input.organizationId,
      outletId: input.outletId,
      userId: input.actorUserId,
      actionType: 'ROLE_GRANTED',
      resourceId: created.customerId,
      resourceType: 'Customer',
      ipAddress: input.ipAddress,
      metadata: { event: 'TENANCY_BOOTSTRAP' },
    });

    return created;
  }

  /** P4.3 — bind device fingerprint to customer after installation / Cognito signup. */
  async enrollDevice(input: {
    customerId: string;
    tenantId: string;
    deviceFingerprint: string;
    biometricEnabled: boolean;
    userId?: string;
    ipAddress: string;
  }): Promise<{ enrollmentId: string; telemetryEvent: 'DEVICE_ENROLLED' }> {
    const customer = await this.customers.findById(input.customerId);
    if (!customer) {
      throw new AppError(404, 'CUSTOMER_NOT_FOUND', 'Customer not found — run tenancy bootstrap first.');
    }

    if (customer.tenantId !== input.tenantId) {
      throw new AppError(403, 'TENANT_MISMATCH', 'Device tenant does not match customer record.');
    }

    const hash = hashDeviceFingerprint(input.deviceFingerprint);
    const existing = await this.enrollments.findByCustomerAndFingerprint(input.customerId, hash);
    if (existing) {
      return { enrollmentId: existing.enrollmentId, telemetryEvent: 'DEVICE_ENROLLED' };
    }

    const created = await this.enrollments.create({
      customerId: input.customerId,
      tenantId: input.tenantId,
      deviceFingerprintHash: hash,
      biometricEnabled: input.biometricEnabled,
      userId: input.userId,
    });

    await auditServiceInstance.log({
      tenantId: input.tenantId,
      organizationId: customer.organizationId,
      outletId: customer.outletId,
      userId: input.userId ?? 'DEVICE',
      actionType: 'ROLE_GRANTED',
      resourceId: created.enrollmentId,
      resourceType: 'DeviceEnrollment',
      ipAddress: input.ipAddress,
      metadata: { event: 'DEVICE_ENROLLED', biometricEnabled: input.biometricEnabled },
    });

    return { enrollmentId: created.enrollmentId, telemetryEvent: 'DEVICE_ENROLLED' };
  }
}

export const tenancyService = new TenancyService();
