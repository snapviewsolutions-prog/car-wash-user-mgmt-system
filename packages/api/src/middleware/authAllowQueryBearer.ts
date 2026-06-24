import { Request, Response, NextFunction } from 'express';
import { authGuard } from './authGuard';

/**
 * For SSE and other browser APIs that cannot set Authorization headers,
 * allow `?access_token=<jwt>` as a fallback (same token as Bearer).
 * Only mount this on routes that require it; keep default authGuard strict elsewhere.
 */
export async function authAllowQueryBearer(
  req: Request,
  res: Response,
  next: NextFunction,
): Promise<void> {
  const qp = req.query.access_token;
  if (typeof qp === 'string' && qp.length > 0 && !req.headers.authorization) {
    req.headers.authorization = `Bearer ${qp}`;
  }
  return authGuard(req, res, next);
}
