import { PricingRule, VehicleCategory, ServiceType } from '@carwash/shared';
import { InMemoryDb, createTimestamp } from '../../repositories/InMemoryDb';

export class PricingRepository {
  async findById(ruleId: string): Promise<PricingRule | null> {
    return InMemoryDb.pricingRules.get(ruleId) || null;
  }

  async findPricingRule(
    outletId: string,
    vehicleCategory: VehicleCategory,
    serviceType: ServiceType
  ): Promise<PricingRule | null> {
    for (const rule of InMemoryDb.pricingRules.values()) {
      if (
        rule.outletId === outletId &&
        rule.vehicleCategory === vehicleCategory &&
        rule.serviceType === serviceType &&
        rule.isActive
      ) {
        return rule;
      }
    }
    return null;
  }

  async create(rule: PricingRule): Promise<PricingRule> {
    InMemoryDb.pricingRules.set(rule.ruleId, rule);
    return rule;
  }

  async update(ruleId: string, updates: Partial<PricingRule>): Promise<PricingRule | null> {
    const rule = await this.findById(ruleId);
    if (!rule) return null;

    const updatedRule: PricingRule = {
      ...rule,
      ...updates,
      updatedAt: createTimestamp(),
    };

    InMemoryDb.pricingRules.set(ruleId, updatedRule);
    return updatedRule;
  }

  async delete(ruleId: string): Promise<void> {
    InMemoryDb.pricingRules.delete(ruleId);
  }

  /** All active pricing rules for an outlet (for UI preview and kiosk). */
  async listByOutlet(outletId: string): Promise<PricingRule[]> {
    return Array.from(InMemoryDb.pricingRules.values()).filter(
      (r) => r.outletId === outletId && r.isActive,
    );
  }
}
