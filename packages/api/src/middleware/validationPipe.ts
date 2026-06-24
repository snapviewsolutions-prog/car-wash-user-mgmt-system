import { Request, Response, NextFunction } from 'express';
import { ZodSchema, ZodError } from 'zod';
import { AppError } from '../shared/errors';

/**
 * Zod Payload Validation Middleware.
 *
 * Requirement 16.3: Returns HTTP 422 with validation errors formatted into code, message, and fields on failure.
 * Requirement 16.6: Validate all request payloads against defined schemas before executing business logic.
 */
export function validationPipe(schema: ZodSchema, source: 'body' | 'query' | 'params' = 'body') {
  return (req: Request, res: Response, next: NextFunction): void => {
    try {
      req[source] = schema.parse(req[source]);
      next();
    } catch (err) {
      if (err instanceof ZodError) {
        const fields = err.errors.map((error) => ({
          field: error.path.join('.') || 'payload',
          reason: error.message,
        }));
        next(
          new AppError(
            422,
            'VALIDATION_FAILED',
            'Request payload failed validation checks.',
            fields
          )
        );
      } else {
        next(err);
      }
    }
  };
}
