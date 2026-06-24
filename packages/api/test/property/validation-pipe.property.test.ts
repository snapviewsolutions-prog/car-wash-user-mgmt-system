/**
 * Property-based test: Input Validation — Plate and Phone
 *
 * Feature: car-wash-management-platform
 * Property 7: Input Validation — Plate and Phone
 *
 * **Validates: Requirements 5.3, 5.4**
 *
 * Property: For any vehicle entry request, if plateNumber is invalid or phone
 * is not exactly 10 digits, the validation pipe must reject it with HTTP 422.
 * If both conform, the validation pipe must accept the payload.
 */

import * as fc from 'fast-check';
import { z } from 'zod';
import { validationPipe } from '../../src/middleware/validationPipe';
import { AppError } from '../../src/shared/errors';
import {
  arbValidPlateNumber,
  arbInvalidPlateNumber,
  arbValidPhoneNumber,
  arbInvalidPhoneNumber,
} from './arbitraries';
import { Request, Response } from 'express';

// Vehicle entry schema conforming to Requirements 5.3 and 5.4
const vehicleEntrySchema = z.object({
  plateNumber: z.string().regex(/^[A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}$/, {
    message: 'Invalid licence plate number format. Expected format: KA-03-MY-4123',
  }),
  phone: z.string().regex(/^[0-9]{10}$/, {
    message: 'Invalid phone number format. Expected exactly 10 decimal digits.',
  }),
});

describe('Feature: car-wash-management-platform, Property 7: Input Validation — Plate and Phone', () => {
  it('correctly accepts matching inputs and rejects mismatched inputs with HTTP 422', () => {
    // We construct 4 scenarios of inputs and check their outcomes:
    // 1. Both valid -> Success
    // 2. Invalid plate, valid phone -> 422 (failing plateNumber)
    // 3. Valid plate, invalid phone -> 422 (failing phone)
    // 4. Both invalid -> 422 (failing both)

    fc.assert(
      fc.property(
        fc.tuple(
          fc.oneof(
            fc.tuple(arbValidPlateNumber, fc.constant(true)),
            fc.tuple(arbInvalidPlateNumber, fc.constant(false))
          ),
          fc.oneof(
            fc.tuple(arbValidPhoneNumber, fc.constant(true)),
            fc.tuple(arbInvalidPhoneNumber, fc.constant(false))
          )
        ),
        ([plateTuple, phoneTuple]) => {
          const [plateNumber, isPlateValid] = plateTuple;
          const [phone, isPhoneValid] = phoneTuple;

          const req = {
            body: {
              plateNumber,
              phone,
            },
          } as unknown as Request;

          const res = {} as Response;

          let nextError: any = null;
          const next = (err?: any) => {
            nextError = err;
          };

          // Run validation middleware
          const middleware = validationPipe(vehicleEntrySchema);
          middleware(req, res, next);

          const expectedSuccess = isPlateValid && isPhoneValid;

          if (expectedSuccess) {
            // Both are valid: next() should be called with no error
            return nextError === null || nextError === undefined;
          } else {
            // At least one is invalid: must return HTTP 422 with structured fields
            const isErrorConforming =
              nextError instanceof AppError &&
              nextError.statusCode === 422 &&
              nextError.code === 'VALIDATION_FAILED' &&
              Array.isArray(nextError.fields);

            if (!isErrorConforming) return false;

            const fields = nextError.fields!;

            if (!isPlateValid) {
              const hasPlateErr = fields.some((f: any) => f.field === 'plateNumber');
              if (!hasPlateErr) return false;
            }

            if (!isPhoneValid) {
              const hasPhoneErr = fields.some((f: any) => f.field === 'phone');
              if (!hasPhoneErr) return false;
            }

            return true;
          }
        }
      ),
      { numRuns: 100 }
    );
  });
});
