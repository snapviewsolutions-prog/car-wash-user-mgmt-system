/**
 * Property-based tests for Core Domain Logic
 *
 * Feature: car-wash-management-platform
 * Property 1: Entity Metadata Completeness
 * Property 8: WashRecord Creation Invariants
 * Property 9: WashStatus Transition Validity
 * Property 10: WashRecord Soft-Delete Invariant
 * Property 17: Pricing Rule Resolution
 * Property 20: Customer Anonymisation Completeness
 *
 * **Validates: Requirements 1.1, 5.1, 5.7, 5.8, 6.1, 6.2, 6.3, 6.4, 6.6, 17.3, 17.4, 19.3, 19.5**
 */

import * as fc from 'fast-check';
import { WashService } from '../../src/modules/wash/WashService';
import { PricingService } from '../../src/modules/pricing/PricingService';
import { CustomerService, customerServiceInstance } from '../../src/modules/customer/CustomerService';
import { PricingRepository } from '../../src/modules/pricing/PricingRepository';
import { WashRepository } from '../../src/modules/wash/WashRepository';
import { CustomerRepository } from '../../src/modules/customer/CustomerRepository';
import { v4 as uuidv4 } from 'uuid';
import {
  arbUser,
  arbPricingRule,
  arbVehicleCategory,
  arbServiceType,
  arbPaymentMethod,
  arbValidPlateNumber,
  arbValidPhoneNumber,
} from './arbitraries';
import { InMemoryDb, createTimestamp } from '../../src/repositories/InMemoryDb';
import { WashStatus, WashRecord, ROLE_HIERARCHY, Role, Customer } from '@carwash/shared';
import { AppError } from '../../src/shared/errors';
import { AuthContext } from '../../src/middleware/authGuard';

describe('Feature: car-wash-management-platform — Core Domain Property Tests', () => {
  let washService: WashService;
  let pricingService: PricingService;
  let customerService: CustomerService;
  let pricingRepository: PricingRepository;
  let washRepository: WashRepository;

  beforeEach(() => {
    InMemoryDb.clearAll();
    washService = new WashService();
    pricingService = new PricingService();
    customerService = new CustomerService();
    pricingRepository = new PricingRepository();
    washRepository = new WashRepository();
  });

  /**
   * Property 1: Entity Metadata Completeness
   */
  it('Property 1: All created domain entities contain complete BaseEntity metadata fields', async () => {
    await fc.assert(
      fc.asyncProperty(
        arbUser('SERVICE_AGENT'),
        arbValidPlateNumber,
        arbValidPhoneNumber,
        arbVehicleCategory,
        arbServiceType,
        async (agentContext, plateNumber, phone, category, serviceType) => {
          // Pre-seed pricing rule so wash creation succeeds
          const price = 500;
          const auth = agentContext as AuthContext;
          await pricingService.createRule(
            {
              tenantId: auth.tenantId,
              organizationId: auth.organizationId,
              outletId: auth.outletId,
              vehicleCategory: category,
              serviceType,
              price,
            },
            auth.userId,
            '127.0.0.1'
          );

          const wash = await washService.createWash(
            {
              plateNumber,
              vehicleCategory: category,
              serviceType,
              customerPhone: phone,
              customerName: 'Prop Test Customer',
            },
            auth
          );

          // Verify BaseEntity metadata fields on the WashRecord
          const hasMetadata =
            wash.tenantId &&
            wash.organizationId &&
            wash.outletId &&
            wash.createdBy &&
            wash.createdAt &&
            wash.updatedAt;

          return !!hasMetadata;
        }
      ),
      { numRuns: 100 }
    );
  });

  /**
   * Property 8: WashRecord Creation Invariants
   */
  it('Property 8: Creating a wash record registers it with Pending status, resolved price, and matching credentials', async () => {
    await fc.assert(
      fc.asyncProperty(
        arbUser('SERVICE_AGENT'),
        arbValidPlateNumber,
        arbValidPhoneNumber,
        arbVehicleCategory,
        arbServiceType,
        async (agentContext, plateNumber, phone, category, serviceType) => {
          const auth = agentContext as AuthContext;
          const price = 850;

          // Seed active pricing rule
          await pricingService.createRule(
            {
              tenantId: auth.tenantId,
              organizationId: auth.organizationId,
              outletId: auth.outletId,
              vehicleCategory: category,
              serviceType,
              price,
            },
            auth.userId,
            '127.0.0.1'
          );

          const wash = await washService.createWash(
            {
              plateNumber,
              vehicleCategory: category,
              serviceType,
              customerPhone: phone,
            },
            auth
          );

          return (
            wash.status === 'Pending' &&
            wash.outletId === auth.outletId &&
            wash.createdBy === auth.userId &&
            wash.price === price &&
            wash.plateNumber === plateNumber &&
            wash.vehicleCategory === category &&
            wash.serviceType === serviceType
          );
        }
      ),
      { numRuns: 100 }
    );
  });

  /**
   * Property 9: WashStatus Transition Validity
   */
  it('Property 9: Transitions enforce permitted sequence, setting corresponding timestamps', async () => {
    await fc.assert(
      fc.asyncProperty(
        arbUser('SERVICE_AGENT'),
        arbValidPlateNumber,
        arbValidPhoneNumber,
        arbVehicleCategory,
        arbServiceType,
        fc.constantFrom<WashStatus>('Pending', 'In-Progress', 'Completed', 'Cancelled'),
        arbPaymentMethod,
        async (agentContext, plateNumber, phone, category, serviceType, targetStatus, payMethod) => {
          const auth = agentContext as AuthContext;
          await pricingService.createRule(
            {
              tenantId: auth.tenantId,
              organizationId: auth.organizationId,
              outletId: auth.outletId,
              vehicleCategory: category,
              serviceType,
              price: 1000,
            },
            auth.userId,
            '127.0.0.1'
          );

          // Start a wash in Pending
          const wash = await washService.createWash({ plateNumber, vehicleCategory: category, serviceType, customerPhone: phone }, auth);

          const allowedFromPending: WashStatus[] = ['In-Progress', 'Cancelled'];

          if (allowedFromPending.includes(targetStatus)) {
            // Should succeed
            const payment = targetStatus === 'Completed' ? { paymentMethod: payMethod, amountPaid: 1000 } : undefined;
            const updated = await washService.transitionStatus(
              wash.washId,
              targetStatus,
              payment,
              undefined,
              auth,
              '127.0.0.1',
            );

            if (targetStatus === 'In-Progress') {
              return updated.status === 'In-Progress' && !!updated.startTime;
            } else if (targetStatus === 'Cancelled') {
              return updated.status === 'Cancelled' && !!updated.cancelledAt;
            }
            return true;
          } else {
            // Must fail with 409
            let failedWith409 = false;
            try {
              const payment = targetStatus === 'Completed' ? { paymentMethod: payMethod, amountPaid: 1000 } : undefined;
              await washService.transitionStatus(
                wash.washId,
                targetStatus,
                payment,
                undefined,
                auth,
                '127.0.0.1',
              );
            } catch (err) {
              if (err instanceof AppError && err.statusCode === 409 && err.code === 'WASH_INVALID_TRANSITION') {
                failedWith409 = true;
              }
            }
            return failedWith409;
          }
        }
      ),
      { numRuns: 100 }
    );
  });

  /**
   * Property 10: WashRecord Soft-Delete Invariant
   */
  it('Property 10: Cancelled wash records are soft-deleted and remain retrievable in the datastore', async () => {
    await fc.assert(
      fc.asyncProperty(
        arbUser('SERVICE_AGENT'),
        arbValidPlateNumber,
        arbValidPhoneNumber,
        arbVehicleCategory,
        arbServiceType,
        async (agentContext, plateNumber, phone, category, serviceType) => {
          const auth = agentContext as AuthContext;
          await pricingService.createRule({
            tenantId: auth.tenantId,
            organizationId: auth.organizationId,
            outletId: auth.outletId,
            vehicleCategory: category,
            serviceType,
            price: 600,
          }, auth.userId, '127.0.0.1');

          const wash = await washService.createWash({ plateNumber, vehicleCategory: category, serviceType, customerPhone: phone }, auth);

          // Transition to Cancelled
          await washService.transitionStatus(wash.washId, 'Cancelled', undefined, undefined, auth, '127.0.0.1');

          // Retrieve from repo
          const retrieved = await washRepository.findById(wash.washId);
          return retrieved !== null && retrieved.status === 'Cancelled';
        }
      ),
      { numRuns: 100 }
    );
  });

  /**
   * Property 17: Pricing Rule Resolution
   */
  it('Property 17: Pricing rule lookup resolves perfectly when seeded, and throws 422 if not configured', async () => {
    await fc.assert(
      fc.asyncProperty(
        fc.uuid(),
        arbVehicleCategory,
        arbServiceType,
        fc.integer({ min: 100, max: 10000 }),
        fc.boolean(), // Is active pricing rule seeded
        async (outletId, category, serviceType, price, seedPricingRule) => {
          InMemoryDb.pricingRules.clear();

          if (seedPricingRule) {
            await pricingService.createRule(
              {
                tenantId: 't-123',
                organizationId: 'o-123',
                outletId,
                vehicleCategory: category,
                serviceType,
                price,
              },
              'user-123',
              '127.0.0.1'
            );

            const resolved = await pricingService.resolvePrice(outletId, category, serviceType);
            return resolved === price;
          } else {
            let threw422 = false;
            try {
              await pricingService.resolvePrice(outletId, category, serviceType);
            } catch (err) {
              if (err instanceof AppError && err.statusCode === 422 && err.code === 'PRICING_RULE_NOT_FOUND') {
                threw422 = true;
              }
            }
            return threw422;
          }
        }
      ),
      { numRuns: 100 }
    );
  });

  /**
   * Property 20: Customer Anonymisation Completeness
   */
  it('Property 20: GDPR deletion replaces names and phone numbers with placeholders, writing AuditLog', async () => {
    await fc.assert(
      fc.asyncProperty(
        arbUser('ORG_ADMIN'),
        arbValidPhoneNumber,
        async (adminContext, phone) => {
          const auth = adminContext as AuthContext;
          const customerRepository = new CustomerRepository();

          // Create a customer
          const customerId = 'cust-' + uuidv4();
          const customer: Customer = {
            customerId,
            tenantId: auth.tenantId,
            organizationId: auth.organizationId,
            outletId: auth.outletId,
            name: 'Original Customer Name',
            phone,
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

          await customerRepository.create(customer);

          InMemoryDb.auditLogs = []; // Reset logs

          // Perform GDPR deletion
          const anonymised = await customerServiceInstance.initiateAnonymisation(customerId, auth.userId, '127.0.0.1');

          // Check audit log
          const logs = InMemoryDb.auditLogs;
          const hasAuditLog =
            logs.length === 1 &&
            logs[0].actionType === 'CUSTOMER_DELETED' &&
            logs[0].resourceId === customerId &&
            logs[0].userId === auth.userId;

          return (
            anonymised.name === '[ANONYMISED]' &&
            anonymised.phone === '0000000000' &&
            anonymised.isAnonymised === true &&
            hasAuditLog
          );
        }
      ),
      { numRuns: 100 }
    );
  });
});
