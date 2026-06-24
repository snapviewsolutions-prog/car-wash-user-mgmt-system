/**
 * Property-based test: Tenant and Outlet Isolation
 *
 * Feature: car-wash-management-platform
 * Property 2: Tenant and Outlet Isolation
 *
 * **Validates: Requirements 1.2, 1.3, 1.6**
 *
 * Property: For any authenticated user U and any resource R, if U's scope
 * does not match R's tenant/outlet scope, the API must reject the request
 * with HTTP 403 (ISOLATION_VIOLATION), except for SUPER_ADMIN or REGIONAL_MANAGER/ORG_ADMIN
 * within the same organization.
 */

import * as fc from 'fast-check';
import { tenantIsolationMiddleware } from '../../src/middleware/tenantIsolation';
import { arbUser } from './arbitraries';
import { AppError } from '../../src/shared/errors';
import { Request, Response } from 'express';

describe('Feature: car-wash-management-platform, Property 2: Tenant and Outlet Isolation', () => {
  it('enforces tenant and outlet isolation rules across all roles and resources', () => {
    fc.assert(
      fc.property(
        arbUser(),
        fc.record({
          tenantId: fc.uuid(),
          organizationId: fc.uuid(),
          outletId: fc.uuid(),
        }),
        (user, resource) => {
          // Setup mock express request & response
          const req = {
            user,
            body: {
              tenantId: resource.tenantId,
              organizationId: resource.organizationId,
              outletId: resource.outletId,
            },
            query: {},
            params: {},
          } as unknown as Request;

          const res = {} as Response;

          let nextError: any = null;
          const next = (err?: any) => {
            nextError = err;
          };

          // Run middleware
          tenantIsolationMiddleware(req, res, next);

          // Evaluate correctness rules
          if (user.role === 'SUPER_ADMIN') {
            // SUPER_ADMIN gets global access, should always bypass isolation checks
            return nextError === null || nextError === undefined;
          }

          if (user.tenantId !== resource.tenantId) {
            // Mismatched tenant is always rejected with 403 (unless SUPER_ADMIN)
            return (
              nextError instanceof AppError &&
              nextError.statusCode === 403 &&
              nextError.code === 'ISOLATION_VIOLATION'
            );
          }

          if (user.role === 'REGIONAL_MANAGER' || user.role === 'ORG_ADMIN') {
            // Regional/Org admin allows cross-outlet but strict organization-level access
            if (user.organizationId !== resource.organizationId) {
              return (
                nextError instanceof AppError &&
                nextError.statusCode === 403 &&
                nextError.code === 'ISOLATION_VIOLATION'
              );
            }
            return nextError === null || nextError === undefined;
          }

          // Lower roles require strict outlet-level access
          if (user.outletId !== resource.outletId) {
            return (
              nextError instanceof AppError &&
              nextError.statusCode === 403 &&
              nextError.code === 'ISOLATION_VIOLATION'
            );
          }

          // If everything matches, next should be called with no error
          return nextError === null || nextError === undefined;
        }
      ),
      { numRuns: 100 }
    );
  });
});
