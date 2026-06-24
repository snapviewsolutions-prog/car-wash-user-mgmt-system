import * as fc from 'fast-check';
import { Role, ROLE_HIERARCHY, VehicleCategory, ServiceType, PaymentMethod, AuditActionType } from '@carwash/shared';

// ---------------------------------------------------------------------------
// Base / Primitive Generators
// ---------------------------------------------------------------------------

/** Generates standard UUIDs or unique strings. */
export const arbId = fc.uuid();

/** Generates standard alphanumeric strings. */
export const arbString = fc.stringOf(fc.constantFrom(...'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'.split('')), { minLength: 5, maxLength: 20 });

// ---------------------------------------------------------------------------
// Tenant / Context Generators
// ---------------------------------------------------------------------------

export const arbTenantContext = fc.record({
  tenantId: fc.uuid(),
  organizationId: fc.uuid(),
  outletId: fc.uuid(),
});

// ---------------------------------------------------------------------------
// User / Role Generators
// ---------------------------------------------------------------------------

export const arbRole = fc.constantFrom(...ROLE_HIERARCHY);

export const arbTimestamp = fc.record({
  seconds: fc.integer({ min: 0, max: 2000000000 }),
  nanoseconds: fc.integer({ min: 0, max: 999999999 }),
}).map(t => ({
  ...t,
  toDate: () => new Date(t.seconds * 1000),
  toMillis: () => t.seconds * 1000,
}));

export const arbUser = (fixedRole?: Role) =>
  fc.record({
    userId: fc.uuid(),
    tenantId: fc.uuid(),
    organizationId: fc.uuid(),
    outletId: fc.uuid(),
    role: fixedRole ? fc.constant(fixedRole) : arbRole,
    email: fc.stringOf(fc.constantFrom(...'abcdefghijklmnopqrstuvwxyz0123456789'.split('')), { minLength: 5, maxLength: 10 }).map(s => s + '@example.com'),
    displayName: fc.stringOf(fc.constantFrom(...'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ '.split('')), { minLength: 5, maxLength: 15 }),
    passwordHash: fc.string({ minLength: 5 }),
    isActive: fc.boolean(),
    customerId: fc.uuid(),
    createdBy: fc.uuid(),
    createdAt: arbTimestamp,
    updatedAt: arbTimestamp,
  });

// ---------------------------------------------------------------------------
// Input Validation (Plate and Phone) Generators
// ---------------------------------------------------------------------------

/** Generates valid plate numbers conforming to ^[A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}$ */
export const arbValidPlateNumber = fc
  .tuple(
    fc.stringOf(fc.constantFrom(...'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')), { minLength: 2, maxLength: 2 }),
    fc.stringOf(fc.constantFrom(...'0123456789'.split('')), { minLength: 2, maxLength: 2 }),
    fc.stringOf(fc.constantFrom(...'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')), { minLength: 1, maxLength: 2 }),
    fc.integer({ min: 1, max: 9999 })
  )
  .map(([letters1, digits1, letters2, num]) => `${letters1}-${digits1}-${letters2}-${num}`);

/** Generates invalid plate numbers that don't match the regex. */
export const arbInvalidPlateNumber = fc
  .string()
  .filter((str) => !/^[A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}$/.test(str));

/** Generates valid phone numbers conforming to exactly 10 decimal digits */
export const arbValidPhoneNumber = fc.stringOf(fc.constantFrom(...'0123456789'.split('')), { minLength: 10, maxLength: 10 });

/** Generates invalid phone numbers (non-numeric, wrong length, etc.) */
export const arbInvalidPhoneNumber = fc
  .string()
  .filter((str) => !/^[0-9]{10}$/.test(str));

// ---------------------------------------------------------------------------
// Wash lifecycle / Pricing / Audit log Generators
// ---------------------------------------------------------------------------

export const arbVehicleCategory = fc.constantFrom<VehicleCategory>('2-Wheeler', 'Hatchback', 'Sedan', 'SUV', 'MPV');
export const arbServiceType = fc.constantFrom<ServiceType>('Full Wash', 'Body Wash');
export const arbPaymentMethod = fc.constantFrom<PaymentMethod>('Cash', 'UPI');

export const arbPricingRule = fc.record({
  ruleId: fc.uuid(),
  tenantId: fc.uuid(),
  organizationId: fc.uuid(),
  outletId: fc.uuid(),
  vehicleCategory: arbVehicleCategory,
  serviceType: arbServiceType,
  price: fc.integer({ min: 100, max: 5000 }),
  isActive: fc.boolean(),
  createdBy: fc.uuid(),
  createdAt: arbTimestamp,
  updatedAt: arbTimestamp,
});

export const arbAuditAction = fc.constantFrom<AuditActionType>(
  'USER_LOGIN',
  'USER_LOGIN_FAILED',
  'USER_LOGOUT',
  'ROLE_GRANTED',
  'ROLE_REVOKED',
  'WASH_CANCELLED',
  'IMAGE_DELETED',
  'IMAGE_ARCHIVED',
  'CUSTOMER_EXPORTED',
  'CUSTOMER_DELETED',
  'RETENTION_POLICY_MODIFIED',
  'OUTLET_OWNERSHIP_CHANGED',
  'PRICING_RULE_CREATED',
  'PRICING_RULE_UPDATED',
  'PRICING_RULE_DELETED',
  'NOTIFICATION_FAILED'
);
