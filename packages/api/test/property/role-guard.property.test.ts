/**
 * Property-based test: Role Hierarchy Enforcement
 *
 * Feature: car-wash-management-platform
 * Property 3: Role Hierarchy Enforcement
 *
 * **Validates: Requirements 3.1, 3.2, 3.3**
 *
 * Property: For any user with role R and any endpoint requiring minimum role R',
 * if R is below R' in the hierarchy, access is denied (HTTP 403 RBAC_INSUFFICIENT_ROLE).
 * Otherwise, access is granted.
 */

import * as fc from 'fast-check';
import { ROLE_HIERARCHY, Role } from '@carwash/shared';
import { roleGuard } from '../../src/middleware/roleGuard';
import { arbUser, arbRole } from './arbitraries';
import { AppError } from '../../src/shared/errors';
import { Request, Response } from 'express';

describe('Feature: car-wash-management-platform, Property 3: Role Hierarchy Enforcement', () => {
  it('enforces rbac role hierarchy across all role pairs', () => {
    fc.assert(
      fc.property(
        arbUser(),
        arbRole,
        (user, requiredRole) => {
          const req = {
            user,
          } as unknown as Request;

          const res = {} as Response;

          let nextError: any = null;
          const next = (err?: any) => {
            nextError = err;
          };

          // Run the role guard middleware factory
          const guard = roleGuard(requiredRole);
          guard(req, res, next);

          const userIndex = ROLE_HIERARCHY.indexOf(user.role);
          const requiredIndex = ROLE_HIERARCHY.indexOf(requiredRole);

          if (userIndex < requiredIndex) {
            // Insufficient role: must return HTTP 403 RBAC_INSUFFICIENT_ROLE
            return (
              nextError instanceof AppError &&
              nextError.statusCode === 403 &&
              nextError.code === 'RBAC_INSUFFICIENT_ROLE'
            );
          } else {
            // Sufficient role: next must be called without error
            return nextError === null || nextError === undefined;
          }
        }
      ),
      { numRuns: 100 }
    );
  });
});
