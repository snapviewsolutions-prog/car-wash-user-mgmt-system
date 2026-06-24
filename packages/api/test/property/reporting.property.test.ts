/**
 * Property-based test: Reporting and Log Sanitization
 *
 * Feature: car-wash-management-platform
 * Property 16: Revenue Aggregation Correctness
 * Property 19: Log Sanitization
 *
 * **Validates: Requirements 8.2, 16.1, 19.3, 19.4**
 */

import * as fc from 'fast-check';
import { v4 as uuidv4 } from 'uuid';
import { ReportService } from '../../src/modules/report/ReportService';
import { StructuredLogger } from '../../src/shared/logger';
import {
  arbUser,
  arbVehicleCategory,
  arbServiceType,
  arbPaymentMethod,
} from './arbitraries';
import { InMemoryDb, createTimestamp } from '../../src/repositories/InMemoryDb';
import { WashRecord } from '@carwash/shared';

describe('Feature: car-wash-management-platform — Reporting and Logging Property Tests', () => {
  let reportService: ReportService;

  beforeEach(() => {
    InMemoryDb.clearAll();
    reportService = new ReportService();
  });

  /**
   * Property 16: Revenue Aggregation Correctness
   */
  it('Property 16: Revenue aggregation accurately totals revenue, transaction counts, and breaks down by method/service', async () => {
    await fc.assert(
      fc.asyncProperty(
        fc.uuid(),
        fc.array(
          fc.record({
            washId: fc.uuid(),
            vehicleId: fc.uuid(),
            customerId: fc.uuid(),
            plateNumber: fc.string(),
            vehicleCategory: arbVehicleCategory,
            serviceType: arbServiceType,
            status: fc.constantFrom('Pending', 'In-Progress', 'Completed', 'Cancelled'),
            price: fc.integer({ min: 100, max: 5000 }),
            amountPaid: fc.integer({ min: 100, max: 5000 }),
            paymentMethod: arbPaymentMethod,
            timestampOffsetHours: fc.integer({ min: -24, max: 24 }),
          }),
          { minLength: 10, maxLength: 50 }
        ),
        async (outletId, washesPayload) => {
          InMemoryDb.washes.clear();

          const now = new Date();

          // Seed washes
          for (const item of washesPayload) {
            const time = new Date(now.getTime() + item.timestampOffsetHours * 60 * 60 * 1000);
            const wash: WashRecord = {
              washId: item.washId,
              vehicleId: item.vehicleId,
              customerId: item.customerId,
              plateNumber: item.plateNumber,
              vehicleCategory: item.vehicleCategory,
              serviceType: item.serviceType,
              assignedStaff: 'staff-123',
              status: item.status as any,
              price: item.price,
              imageIds: [],
              deadline: createTimestamp(new Date(time.getTime() + 45 * 60 * 1000)),
              deadlineWarning: false,
              tenantId: 'tenant-123',
              organizationId: 'org-123',
              outletId,
              createdBy: 'user-123',
              createdAt: createTimestamp(time),
              updatedAt: createTimestamp(time),
            };

            if (item.status === 'Completed') {
              wash.endTime = createTimestamp(time);
              wash.amountPaid = item.amountPaid;
              wash.paymentMethod = item.paymentMethod;
            } else if (item.status === 'Cancelled') {
              wash.cancelledAt = createTimestamp(time);
            }

            InMemoryDb.washes.set(wash.washId, wash);
          }

          // Query range: 48 hours ago to 48 hours from now (captures everything)
          const startDate = new Date(now.getTime() - 48 * 60 * 60 * 1000);
          const endDate = new Date(now.getTime() + 48 * 60 * 60 * 1000);

          const summary = await reportService.getRevenueSummary(outletId, startDate, endDate);

          // Manually compute aggregates
          let totalRevenue = 0;
          let completedCount = 0;
          const serviceBreakdown: Record<string, number> = {};
          const paymentBreakdown: Record<string, number> = {};

          for (const w of InMemoryDb.washes.values()) {
            if (
              w.outletId === outletId &&
              w.status === 'Completed' &&
              w.endTime &&
              w.endTime.toMillis() >= startDate.getTime() &&
              w.endTime.toMillis() <= endDate.getTime()
            ) {
              const amount = w.amountPaid || 0;
              totalRevenue += amount;
              completedCount++;

              serviceBreakdown[w.serviceType] = (serviceBreakdown[w.serviceType] || 0) + amount;
              paymentBreakdown[w.paymentMethod || 'UNKNOWN'] =
                (paymentBreakdown[w.paymentMethod || 'UNKNOWN'] || 0) + amount;
            }
          }

          // Assert match
          const hasTotalMatch = summary.totalRevenue === totalRevenue;
          const hasCountMatch = summary.completedWashCount === completedCount;

          let hasServiceMatch = true;
          for (const [srv, amt] of Object.entries(serviceBreakdown)) {
            if (summary.revenueByServiceType[srv] !== amt) {
              hasServiceMatch = false;
              break;
            }
          }

          let hasPaymentMatch = true;
          for (const [pm, amt] of Object.entries(paymentBreakdown)) {
            if (summary.revenueByPaymentMethod[pm] !== amt) {
              hasPaymentMatch = false;
              break;
            }
          }

          return hasTotalMatch && hasCountMatch && hasServiceMatch && hasPaymentMatch;
        }
      ),
      { numRuns: 100 }
    );
  });

  /**
   * Property 19: Log Sanitization
   */
  it('Property 19: Worker logs must be structured JSON and redact secrets and phone number PII', () => {
    fc.assert(
      fc.property(
        fc.string({ minLength: 5 }), // Dynamic secret to redact
        fc.stringOf(fc.constantFrom(...'0123456789'.split('')), { minLength: 10, maxLength: 10 }), // PII phone number
        fc.string(), // Random log message content
        (secretKey, phoneNumber, randomMessage) => {
          const testLogger = new StructuredLogger();
          testLogger.addSecret(secretKey);

          // Construct log message containing secret and PII
          const message = `Log task results: Key is ${secretKey}. Customer phone: ${phoneNumber}. Details: ${randomMessage}`;

          const logOutput = testLogger.info(message);

          // 1. Verify valid JSON
          let parsed: any;
          try {
            parsed = JSON.parse(logOutput);
          } catch {
            return false;
          }

          // 2. Verify Level, Message, and Timestamp fields exist
          const hasRequiredFields =
            parsed.level === 'info' &&
            typeof parsed.message === 'string' &&
            typeof parsed.timestamp === 'string';

          if (!hasRequiredFields) return false;

          // 3. Verify secret and phone number are sanitized/redacted
          const leaksSecret = parsed.message.includes(secretKey);
          const leaksPhone = parsed.message.includes(phoneNumber);

          return !leaksSecret && !leaksPhone;
        }
      ),
      { numRuns: 100 }
    );
  });
});
