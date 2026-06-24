import { Request, Response, NextFunction } from 'express';
import { appLogger } from '../shared/logger';

/**
 * P10.3 — structured access logs with request_id, wash_id, customer_id (hashed phone-safe).
 */
export function requestLoggingMiddleware(req: Request, res: Response, next: NextFunction): void {
  const started = Date.now();

  res.on('finish', () => {
    const washId =
      (req.params.washId as string | undefined) ??
      (typeof req.body?.washId === 'string' ? req.body.washId : undefined);
    const customerId =
      req.user?.customerId ??
      (typeof req.body?.customerId === 'string' ? req.body.customerId : undefined);

    appLogger.info('http_request', {
      request_id: req.id,
      method: req.method,
      path: req.path,
      status: res.statusCode,
      duration_ms: Date.now() - started,
      wash_id: washId,
      customer_id: customerId,
      user_id: req.user?.userId,
    });
  });

  next();
}
