/**
 * Integration Test: Role Permission Matrix
 *
 * Feature: car-wash-management-platform
 * Permission Tests
 *
 * **Validates: Requirements 3.1, 3.2, 3.3**
 *
 * Verifies every (role, endpoint) combination returns the correct HTTP status
 * (passed or 403 RBAC_INSUFFICIENT_ROLE) for all 7 roles × core defined endpoints.
 */

import jwt from 'jsonwebtoken';
import { createApp } from '../../src/app';
import { InMemoryDb, createTimestamp } from '../../src/repositories/InMemoryDb';
import { User, Role, ROLE_HIERARCHY } from '@carwash/shared';
import { UserRepository } from '../../src/modules/user/UserRepository';

// Custom lightweight Express dispatcher
function makeRequest(
  app: any,
  method: string,
  path: string,
  options: {
    body?: any;
    headers?: Record<string, string>;
  } = {}
): Promise<{ status: number; body: any }> {
  return new Promise((resolve) => {
    let statusCode = 200;
    let responseBody: any = null;

    const rawHeaders = options.headers || {};
    const normalizedHeaders: Record<string, string> = { 'content-type': 'application/json' };
    for (const [key, value] of Object.entries(rawHeaders)) {
      normalizedHeaders[key.toLowerCase()] = value;
    }

    const req: any = {
      method,
      url: path,
      body: options.body || {},
      headers: normalizedHeaders,
      params: {},
      query: {},
      ip: '127.0.0.1',
      socket: {},
      on: () => {},
      get: (name: string) => normalizedHeaders[name.toLowerCase()],
    };

    const res: any = {
      setHeader() { return this; },
      status(code: number) {
        statusCode = code;
        return this;
      },
      json(body: any) {
        responseBody = body;
        resolve({ status: statusCode, body: responseBody });
      },
      end(data?: any) {
        resolve({ status: statusCode, body: responseBody });
      },
    };

    app(req, res, (err?: any) => {
      if (err) {
        resolve({ status: err.statusCode || 500, body: err });
      }
    });
  });
}

describe('Car Wash Management Platform — RBAC Permissions Matrix Tests', () => {
  const app = createApp();
  const userRepository = new UserRepository();
  const jwtSecret = process.env.JWT_SECRET || 'test-secret-key-at-least-thirty-two-chars-long';

  const tenantId = 't-rbac-1';
  const organizationId = 'org-rbac-1';
  const outletId = 'outlet-rbac-1';

  // Core endpoints list and their required minimum roles
  const endpoints = [
    { method: 'POST', path: '/api/v1/washes', minRole: 'SERVICE_AGENT' as Role },
    { method: 'PUT', path: '/api/v1/washes/wash-123/status', minRole: 'SERVICE_AGENT' as Role },
    { method: 'GET', path: '/api/v1/washes/queue', minRole: 'READ_ONLY_AUDITOR' as Role },
    { method: 'POST', path: '/api/v1/images/upload', minRole: 'SERVICE_AGENT' as Role },
    { method: 'DELETE', path: '/api/v1/images/img-123', minRole: 'SERVICE_AGENT' as Role },
    { method: 'GET', path: '/api/v1/customers/cust-123/export', minRole: 'ORG_ADMIN' as Role },
    { method: 'POST', path: '/api/v1/customers/cust-123/anonymise', minRole: 'ORG_ADMIN' as Role },
    { method: 'POST', path: '/api/v1/pricing/rules', minRole: 'ORG_ADMIN' as Role },
    { method: 'GET', path: '/api/v1/reports/revenue', minRole: 'SUPERVISOR' as Role },
    { method: 'GET', path: '/api/v1/audit/logs', minRole: 'READ_ONLY_AUDITOR' as Role },
    { method: 'POST', path: '/api/v1/plates/recognize', minRole: 'SERVICE_AGENT' as Role },
  ];

  beforeAll(async () => {
    InMemoryDb.clearAll();

    // Create a representative active user for each role in our in-memory DB
    for (const role of ROLE_HIERARCHY) {
      const user: User = {
        userId: `user-role-${role}`,
        tenantId,
        organizationId,
        outletId,
        email: `agent.${role.toLowerCase()}@carwash.com`,
        displayName: `Agent ${role}`,
        role,
        isActive: true,
        createdBy: 'SYSTEM',
        createdAt: createTimestamp(),
        updatedAt: createTimestamp(),
      };
      await userRepository.create(user);
    }
  });

  // Dynamically generate matrix tests
  for (const role of ROLE_HIERARCHY) {
    describe(`Role Permission Verification: ${role}`, () => {
      let token: string;

      beforeAll(() => {
        const payload = {
          userId: `user-role-${role}`,
          tenantId,
          organizationId,
          outletId,
          role,
        };
        token = `Bearer ${jwt.sign(payload, jwtSecret)}`;
      });

      for (const endpoint of endpoints) {
        it(`${endpoint.method} ${endpoint.path} — should respond with correct RBAC isolation status`, async () => {
          const res = await makeRequest(app, endpoint.method, endpoint.path, {
            headers: { Authorization: token },
          });

          const userIndex = ROLE_HIERARCHY.indexOf(role);
          const requiredIndex = ROLE_HIERARCHY.indexOf(endpoint.minRole);

          if (userIndex < requiredIndex) {
            // Role is insufficient: MUST return HTTP 403 Forbidden
            expect(res.status).toBe(403);
            expect(res.body.code).toBe('RBAC_INSUFFICIENT_ROLE');
          } else {
            // Role is sufficient: MUST NOT return HTTP 403 Forbidden!
            // It might return 422 (validation error due to empty body), 404 (not found resource), or 200, but NEVER 403!
            expect(res.status).not.toBe(403);
          }
        });
      }
    });
  }
});
