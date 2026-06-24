import { Request, Response, NextFunction } from 'express';
import { AppError } from '../shared/errors';

/**
 * Global Express error handling middleware.
 *
 * Requirement 16.3: Returns HTTP 422 with structured code, message, and fields on validation failure.
 * Requirement 16.4: Maps domain errors to HTTP responses, strips stack traces from 500 responses,
 * and includes the X-Request-Id in the error envelope and header.
 */
export function errorHandler(
  err: Error,
  req: Request,
  res: Response,
  _next: NextFunction
): void {
  const reqId = req.id || 'N/A';

  if (err instanceof AppError) {
    const errorResponse: any = {
      code: err.code,
      message: err.message,
    };

    if (err.fields && err.fields.length > 0) {
      errorResponse.fields = err.fields;
    }

    // Set the X-Request-Id response header just in case it wasn't set earlier
    res.setHeader('X-Request-Id', reqId);
    res.status(err.statusCode).json(errorResponse);
    return;
  }

  // Handle internal/unexpected server errors (500)
  // Structured logging (without logging secrets or PII)
  console.error(`[error] Request ID: ${reqId} — Unhandled Exception:`, err.message);

  res.setHeader('X-Request-Id', reqId);
  res.status(500).json({
    code: 'INTERNAL_SERVER_ERROR',
    message: 'An unexpected internal server error occurred.',
  });
}
