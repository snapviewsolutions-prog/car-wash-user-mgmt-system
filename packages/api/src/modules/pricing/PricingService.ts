import { PricingRule, VehicleCategory, ServiceType } from '@carwash/shared';
import { v4 as uuidv4 } from 'uuid';
import { PricingRepository } from './PricingRepository';
import { auditServiceInstance } from '../audit/AuditService';
import { AppError } from '../../shared/errors';
import { createTimestamp } from '../../repositories/InMemoryDb';

export class PricingService {
  private pricingRepository = new PricingRepository();

  /**
   * Resolves the price for a wash record based on outlet rules.
   *
   * Requirement 17.3: Resolve price by looking up the outlet's pricing rules.
   * Requirement 17.4: Return HTTP 422 if no pricing rule exists in the configuration.
   */
  async resolvePrice(
    outletId: string,
    vehicleCategory: VehicleCategory,
    serviceType: ServiceType
  ): Promise<number> {
    const rule = await this.pricingRepository.findPricingRule(outletId, vehicleCategory, serviceType);

    if (!rule) {
      throw new AppError(
        422,
        'PRICING_RULE_NOT_FOUND',
        `No active pricing rule found for outlet ${outletId}, vehicle category: ${vehicleCategory}, service: ${serviceType}.`
      );
    }

    return rule.price;
  }

  /**
   * Creates a pricing rule and writes to audit log.
   *
   * Requirement 17.5: Generate AuditLog entry with previous and new values.
   */
  async createRule(
    params: {
      tenantId: string;
      organizationId: string;
      outletId: string;
      vehicleCategory: VehicleCategory;
      serviceType: ServiceType;
      price: number;
    },
    actingUserId: string,
    ipAddress: string
  ): Promise<PricingRule> {
    const rule: PricingRule = {
      ruleId: uuidv4(),
      tenantId: params.tenantId,
      organizationId: params.organizationId,
      outletId: params.outletId,
      vehicleCategory: params.vehicleCategory,
      serviceType: params.serviceType,
      price: params.price,
      isActive: true,
      createdBy: actingUserId,
      createdAt: createTimestamp(),
      updatedAt: createTimestamp(),
    };

    const created = await this.pricingRepository.create(rule);

    await auditServiceInstance.log({
      tenantId: rule.tenantId,
      organizationId: rule.organizationId,
      outletId: rule.outletId,
      userId: actingUserId,
      actionType: 'PRICING_RULE_CREATED',
      resourceId: rule.ruleId,
      resourceType: 'PricingRule',
      ipAddress,
      metadata: { newValue: rule },
    });

    return created;
  }

  /**
   * Updates a pricing rule and writes to audit log.
   *
   * Requirement 17.5: Generate AuditLog entry with previous and new values.
   */
  async updateRule(
    ruleId: string,
    updates: Partial<Pick<PricingRule, 'price' | 'isActive'>>,
    actingUserId: string,
    ipAddress: string
  ): Promise<PricingRule> {
    const original = await this.pricingRepository.findById(ruleId);
    if (!original) {
      throw new AppError(404, 'PRICING_RULE_NOT_FOUND', 'Pricing rule not found.');
    }

    const updated = await this.pricingRepository.update(ruleId, updates);

    await auditServiceInstance.log({
      tenantId: original.tenantId,
      organizationId: original.organizationId,
      outletId: original.outletId,
      userId: actingUserId,
      actionType: 'PRICING_RULE_UPDATED',
      resourceId: ruleId,
      resourceType: 'PricingRule',
      ipAddress,
      metadata: { previousValue: original, newValue: updated },
    });

    return updated!;
  }

  /**
   * Deletes a pricing rule and writes to audit log.
   *
   * Requirement 17.5: Generate AuditLog entry with previous and new values.
   */
  async deleteRule(ruleId: string, actingUserId: string, ipAddress: string): Promise<void> {
    const original = await this.pricingRepository.findById(ruleId);
    if (!original) {
      throw new AppError(404, 'PRICING_RULE_NOT_FOUND', 'Pricing rule not found.');
    }

    await this.pricingRepository.delete(ruleId);

    await auditServiceInstance.log({
      tenantId: original.tenantId,
      organizationId: original.organizationId,
      outletId: original.outletId,
      userId: actingUserId,
      actionType: 'PRICING_RULE_DELETED',
      resourceId: ruleId,
      resourceType: 'PricingRule',
      ipAddress,
      metadata: { deletedValue: original },
    });
  }

  /** Active rules for kiosk / staff UI previews (no audit). */
  async listOutletRules(outletId: string) {
    return this.pricingRepository.listByOutlet(outletId);
  }
}
export const pricingServiceInstance = new PricingService();
