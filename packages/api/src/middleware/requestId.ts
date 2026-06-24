import crypto from 'crypto';
import { Request, Response, NextFunction } from 'express';

declare global {
  namespace Express {
    interface Request {
      id: string;
    }
  }
}

/**
 * Middleware to assign a unique request ID to each incoming request.
 *
 * Requirement 16.5: The API SHALL include an X-Request-Id header in every response,
 * containing a unique identifier for the request, to facilitate log correlation.
 */
export function requestIdMiddleware(req: Request, res: Response, next: NextFunction): void {
  const reqId = crypto.randomUUID();
  req.id = reqId;
  res.setHeader('X-Request-Id', reqId);
  next();
}
