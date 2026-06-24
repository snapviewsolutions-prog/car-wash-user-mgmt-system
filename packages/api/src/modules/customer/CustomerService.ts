import { Customer, Vehicle, ConsentFlags } from '@carwash/shared';
import { CustomerRepository } from './CustomerRepository';
import { VehicleRepository } from './VehicleRepository';
import { auditServiceInstance } from '../audit/AuditService';
import { AppError } from '../../shared/errors';
import { InMemoryDb, createTimestamp } from '../../repositories/InMemoryDb';

export class CustomerService {
  private customerRepository = new CustomerRepository();
  private vehicleRepository = new VehicleRepository();

  /**
   * Looks up a customer and vehicle by plate number scoped to an outlet (Requirement 5.2).
   */
  async lookup(
    plateNumber: string,
    outletId: string,
  ): Promise<{ customer: Customer; vehicle: Vehicle } | null> {
    const vehicle = await this.vehicleRepository.findByPlate(plateNumber);
    if (!vehicle || vehicle.outletId !== outletId) {
      return null;
    }

    const customer = await this.customerRepository.findById(vehicle.customerId);
    if (!customer) return null;

    return { customer, vehicle };
  }

  /**
   * GDPR Data Portability.
   *
   * Requirement 19.1: Exports all data associated with a customer as a structured JSON.
   */
  async exportData(customerId: string): Promise<Record<string, unknown>> {
    const customer = await this.customerRepository.findById(customerId);
    if (!customer) {
      throw new AppError(404, 'CUSTOMER_NOT_FOUND', 'Customer not found.');
    }

    // Find all vehicles associated with this customer
    const vehicles: Vehicle[] = [];
    for (const vehicle of InMemoryDb.vehicles.values()) {
      if (vehicle.customerId === customerId) {
        vehicles.push(vehicle);
      }
    }

    // Find all washes associated with this customer
    const washes = Array.from(InMemoryDb.washes.values()).filter(
      (wash) => wash.customerId === customerId
    );

    // Find all images associated with this customer
    const images = Array.from(InMemoryDb.images.values()).filter(
      (img) => img.customerId === customerId
    );

    return {
      customer,
      vehicles,
      washes,
      images,
    };
  }

  /**
   * GDPR Right to Be Forgotten.
   *
   * Requirement 19.2: Delete/Anonymise personal data.
   * Requirement 19.3: Replace fields, schedule image records for archival before permanent deletion.
   */
  async initiateAnonymisation(
    customerId: string,
    actingUserId: string,
    ipAddress: string
  ): Promise<Customer> {
    const customer = await this.customerRepository.findById(customerId);
    if (!customer) {
      throw new AppError(404, 'CUSTOMER_NOT_FOUND', 'Customer not found.');
    }

    // Anonymise the customer document
    const anonymisedCustomer = await this.customerRepository.anonymise(customerId);

    // Find all image records for this customer and accelerate their retentionExpiry to now
    // so they are processed for archival on the next scheduler run (Requirement 19.3)
    const nowTimestamp = createTimestamp();
    for (const [imgId, img] of InMemoryDb.images.entries()) {
      if (img.customerId === customerId) {
        InMemoryDb.images.set(imgId, {
          ...img,
          retentionExpiry: nowTimestamp,
        });
      }
    }

    // Requirement 19.5: Create AuditLog entry of type CUSTOMER_DELETED
    await auditServiceInstance.log({
      tenantId: customer.tenantId,
      organizationId: customer.organizationId,
      outletId: customer.outletId,
      userId: actingUserId,
      actionType: 'CUSTOMER_DELETED',
      resourceId: customerId,
      resourceType: 'Customer',
      ipAddress,
    });

    return anonymisedCustomer!;
  }

  /**
   * Requirement 327: Update customer privacy consent flags.
   */
  async updateConsent(customerId: string, flags: ConsentFlags): Promise<Customer> {
    const customer = await this.customerRepository.findById(customerId);
    if (!customer) {
      throw new AppError(404, 'CUSTOMER_NOT_FOUND', 'Customer not found.');
    }

    const updated = await this.customerRepository.updateConsent(customerId, flags);
    return updated!;
  }
}
export const customerServiceInstance = new CustomerService();
