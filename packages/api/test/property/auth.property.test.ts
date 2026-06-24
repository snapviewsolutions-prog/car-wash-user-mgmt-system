/**
 * Property-based test: Authentication Security and Auditing
 *
 * Feature: car-wash-management-platform
 * Property 4: JWT Expiry Invariant
 * Property 5: Refresh Token Round-Trip
 * Property 6: Login Audit Coverage
 *
 * **Validates: Requirements 2.2, 2.4, 2.7**
 */

import * as fc from 'fast-check';
import jwt from 'jsonwebtoken';
import { AuthService } from '../../src/modules/auth/AuthService';
import { UserRepository } from '../../src/modules/user/UserRepository';
import { arbUser } from './arbitraries';
import { InMemoryDb, createTimestamp } from '../../src/repositories/InMemoryDb';
import { User } from '@carwash/shared';

describe('Feature: car-wash-management-platform — Authentication Property Tests', () => {
  let authService: AuthService;
  let userRepository: UserRepository;

  beforeEach(() => {
    InMemoryDb.clearAll();
    authService = new AuthService();
    userRepository = new UserRepository();
  });

  /**
   * Property 4: JWT Expiry Invariant
   */
  it('Property 4: JWT access token expiry is strictly <= 24 hours (86,400 seconds)', () => {
    fc.assert(
      fc.property(arbUser(), (userContext) => {
        const user = userContext as User;
        const token = authService.issueJwt(user, 86400);
        const decoded = jwt.decode(token) as any;

        const duration = decoded.exp - decoded.iat;
        return duration <= 86400 && duration > 0;
      }),
      { numRuns: 100 }
    );
  });

  /**
   * Property 5: Refresh Token Round-Trip
   */
  it('Property 5: Exchanging a valid refresh token produces a matching, valid access JWT', async () => {
    await fc.assert(
      fc.asyncProperty(arbUser(), async (userContext) => {
        InMemoryDb.clearAll();

        // Seed the user in our in-memory DB so refreshToken lookup succeeds
        const user = {
          ...userContext,
          isActive: true,
          createdAt: createTimestamp(),
          updatedAt: createTimestamp(),
        } as User;
        await userRepository.create(user);

        // Issue refresh token
        const authData = await authService.loginWithPassword(
          user.email,
          user.passwordHash || 'password123', // Standard test fallback password
          '127.0.0.1'
        );

        // Exchange it
        const refreshData = await authService.refreshToken(authData.refreshToken);
        const decodedAccess = jwt.decode(refreshData.accessToken) as any;

        // Verify claims
        const duration = decodedAccess.exp - decodedAccess.iat;
        return (
          duration <= 86400 &&
          decodedAccess.userId === user.userId &&
          decodedAccess.tenantId === user.tenantId &&
          decodedAccess.role === user.role
        );
      }),
      { numRuns: 100 }
    );
  });

  /**
   * Property 6: Login Audit Coverage
   */
  it('Property 6: Successful and failed login attempts always write exactly one audit log', async () => {
    await fc.assert(
      fc.asyncProperty(
        arbUser(),
        fc.string({ minLength: 5 }),
        fc.boolean(), // Is success login scenario
        fc.ipV4(),
        async (userContext, attemptedPassword, isSuccessScenario, ipAddress) => {
          InMemoryDb.auditLogs = []; // Reset logs

          const seededPassword = 'seeded-correct-password';
          const user = {
            ...userContext,
            isActive: true,
            passwordHash: seededPassword, // Mock password verify
            createdAt: createTimestamp(),
            updatedAt: createTimestamp(),
          } as User;

          await userRepository.create(user);

          const email = user.email;
          // Prefix failed attempts so a random generated string cannot equal seededPassword.
          const passwordToTry = isSuccessScenario ? seededPassword : `wrong-${attemptedPassword}`;

          try {
            await authService.loginWithPassword(email, passwordToTry, ipAddress);
          } catch {
            // Swallow credentials error
          }

          // Assert exactly one audit log was created
          const logs = InMemoryDb.auditLogs;
          if (logs.length !== 1) return false;

          const log = logs[0];

          if (isSuccessScenario && passwordToTry === seededPassword) {
            return (
              log.actionType === 'USER_LOGIN' &&
              log.userId === user.userId &&
              log.ipAddress === ipAddress
            );
          } else {
            return (
              log.actionType === 'USER_LOGIN_FAILED' &&
              log.ipAddress === ipAddress
            );
          }
        }
      ),
      { numRuns: 100 }
    );
  });
});
