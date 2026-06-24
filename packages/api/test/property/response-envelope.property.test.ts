/**
 * Property-based test: API Response Envelope Invariants
 *
 * Feature: car-wash-management-platform
 * Property 18: API Response Envelope Invariants
 *
 * **Validates: Requirements 16.2, 16.3, 16.5**
 *
 * Property: List responses must carry a valid pagination envelope.
 * Any request must return X-Request-Id in the header.
 * 422 errors must contain a code, message, and a non-empty fields list.
 */

import * as fc from 'fast-check';
import { requestIdMiddleware } from '../../src/middleware/requestId';
import { errorHandler } from '../../src/middleware/errorHandler';
import { Request, Response } from 'express';
import { AppError } from '../../src/shared/errors';
import { formatPaginatedResponse } from '../../src/shared/utils';

describe('Feature: car-wash-management-platform, Property 18: API Response Envelope Invariants', () => {
  /**
   * 1. Pagination envelope invariants (Requirement 16.2)
   */
  it('guarantees that formatPaginatedResponse creates a valid pagination envelope', () => {
    fc.assert(
      fc.property(
        fc.array(fc.anything()),
        fc.integer({ min: 1 }),
        fc.integer({ min: 1, max: 200 }),
        fc.integer({ min: 0 }),
        (data, page, pageSize, totalCount) => {
          const envelope = formatPaginatedResponse(data, page, pageSize, totalCount);

          return (
            Array.isArray(envelope.data) &&
            envelope.page === page &&
            envelope.pageSize === pageSize &&
            envelope.totalCount === totalCount &&
            envelope.totalPages === Math.ceil(totalCount / pageSize) &&
            envelope.totalPages >= 0
          );
        }
      ),
      { numRuns: 100 }
    );
  });

  /**
   * 2. X-Request-Id header invariant (Requirement 16.5)
   */
  it('guarantees that every request yields a non-empty X-Request-Id response header', () => {
    fc.assert(
      fc.property(fc.string(), (testUrl) => {
        const req = {
          url: testUrl,
        } as unknown as Request;

        const headers: Record<string, string> = {};
        const res = {
          setHeader: (key: string, value: string) => {
            headers[key] = value;
          },
        } as unknown as Response;

        const next = () => {};

        requestIdMiddleware(req, res, next);

        const requestId = headers['X-Request-Id'];
        return (
          typeof requestId === 'string' &&
          requestId.length > 0 &&
          req.id === requestId
        );
      }),
      { numRuns: 100 }
    );
  });

  /**
   * 3. Invalid payload error envelope (Requirement 16.3)
   */
  it('guarantees that global error handler outputs a non-empty fields list for 422 validation errors', () => {
    fc.assert(
      fc.property(
        fc.string({ minLength: 1 }),
        fc.array(
          fc.record({
            field: fc.string({ minLength: 1 }),
            reason: fc.string({ minLength: 1 }),
          }),
          { minLength: 1 }
        ),
        (errorMessage, fields) => {
          const req = {
            id: 'mock-req-id',
          } as unknown as Request;

          let responseStatus: number | null = null;
          let responseBody: any = null;
          const headers: Record<string, string> = {};

          const res = {
            setHeader: (key: string, value: string) => {
              headers[key] = value;
            },
            status: (code: number) => {
              responseStatus = code;
              return res;
            },
            json: (body: any) => {
              responseBody = body;
              return res;
            },
          } as unknown as Response;

          const error = new AppError(422, 'VALIDATION_FAILED', errorMessage, fields);

          errorHandler(error, req, res, () => {});

          return (
            responseStatus === 422 &&
            responseBody !== null &&
            responseBody.code === 'VALIDATION_FAILED' &&
            responseBody.message === errorMessage &&
            Array.isArray(responseBody.fields) &&
            responseBody.fields.length === fields.length &&
            headers['X-Request-Id'] === 'mock-req-id'
          );
        }
      ),
      { numRuns: 100 }
    );
  });
});
