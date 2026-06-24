/**
 * Seeds in-memory demo data for local development when the API starts.
 * Not used in strict production deployments that replace InMemoryDb.
 */
import bcrypt from 'bcryptjs';
import { User, PricingRule } from '@carwash/shared';
import { InMemoryDb, createTimestamp } from '../repositories/InMemoryDb';
import { v4 as uuidv4 } from 'uuid';

const DEMO_TENANT = 'tenant-demo';
const DEMO_ORG = 'org-demo';
const DEMO_OUTLET = 'outlet-demo';

const DEMO_CUSTOMER = 'customer-demo';

export function seedDevData(): void {
  if (InMemoryDb.users.size > 0) {
    return;
  }

  const agentHash = bcrypt.hashSync('password123', 10);
  const agent: User = {
    userId: 'user-agent-demo',
    email: 'agent@demo.carwash.local',
    displayName: 'Demo Service Agent',
    passwordHash: agentHash,
    role: 'SERVICE_AGENT',
    isActive: true,
    tenantId: DEMO_TENANT,
    organizationId: DEMO_ORG,
    outletId: DEMO_OUTLET,
    customerId: DEMO_CUSTOMER,
    createdBy: 'SYSTEM',
    createdAt: createTimestamp(),
    updatedAt: createTimestamp(),
  };

  const manager: User = {
    userId: 'user-manager-demo',
    email: 'manager@demo.carwash.local',
    displayName: 'Demo Outlet Manager',
    passwordHash: agentHash,
    role: 'OUTLET_MANAGER',
    isActive: true,
    tenantId: DEMO_TENANT,
    organizationId: DEMO_ORG,
    outletId: DEMO_OUTLET,
    customerId: DEMO_CUSTOMER,
    createdBy: 'SYSTEM',
    createdAt: createTimestamp(),
    updatedAt: createTimestamp(),
  };

  const auditor: User = {
    userId: 'user-auditor-demo',
    email: 'auditor@demo.carwash.local',
    displayName: 'Demo Auditor',
    passwordHash: agentHash,
    role: 'READ_ONLY_AUDITOR',
    isActive: true,
    tenantId: DEMO_TENANT,
    organizationId: DEMO_ORG,
    outletId: DEMO_OUTLET,
    customerId: DEMO_CUSTOMER,
    createdBy: 'SYSTEM',
    createdAt: createTimestamp(),
    updatedAt: createTimestamp(),
  };

  InMemoryDb.users.set(agent.userId, agent);
  InMemoryDb.users.set(manager.userId, manager);
  InMemoryDb.users.set(auditor.userId, auditor);

  const combos: Array<{ cat: PricingRule['vehicleCategory']; srv: PricingRule['serviceType']; price: number }> = [
    { cat: '2-Wheeler', srv: 'Full Wash', price: 250 },
    { cat: 'Hatchback', srv: 'Full Wash', price: 400 },
    { cat: 'Sedan', srv: 'Full Wash', price: 450 },
    { cat: 'SUV', srv: 'Full Wash', price: 450 },
    { cat: 'MPV', srv: 'Full Wash', price: 500 },
    { cat: 'Hatchback', srv: 'Body Wash', price: 350 },
    { cat: 'Sedan', srv: 'Body Wash', price: 400 },
    { cat: 'SUV', srv: 'Body Wash', price: 400 },
    { cat: 'MPV', srv: 'Body Wash', price: 450 },
  ];

  for (const c of combos) {
    const rule: PricingRule = {
      ruleId: uuidv4(),
      tenantId: DEMO_TENANT,
      organizationId: DEMO_ORG,
      outletId: DEMO_OUTLET,
      vehicleCategory: c.cat,
      serviceType: c.srv,
      price: c.price,
      isActive: true,
      createdBy: 'SYSTEM',
      createdAt: createTimestamp(),
      updatedAt: createTimestamp(),
    };
    InMemoryDb.pricingRules.set(rule.ruleId, rule);
  }

  console.log(
    '[seed] Demo users seeded: agent@demo.carwash.local, manager@demo.carwash.local, auditor@demo.carwash.local — password123',
  );
}

export { DEMO_OUTLET, DEMO_ORG, DEMO_TENANT };
