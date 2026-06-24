import { NextFunction, Request, Response } from 'express';
import { AppError } from '../shared/errors';

/**
 * Shared secret for Cognito Post-Confirmation Lambdas or admin jobs calling
 * `POST /api/v1/auth/internal/provision-user` (Part P1.4).
 */
export function provisioningSecretGuard(req: Request, res: Response, next: NextFunction): void {
  const expected = process.env.PROVISION_WEBHOOK_SECRET?.trim();
  if (!expected) {
    next(
      new AppError(
        503,
        'PROVISIONING_DISABLED',
        'Cognito provisioning is disabled because PROVISION_WEBHOOK_SECRET is not configured.',
      ),
    );
    return;
  }
  const supplied = req.header('x-provisioning-secret');
  if (supplied !== expected) {
    next(new AppError(401, 'PROVISIONING_UNAUTHORIZED', 'Invalid provisioning secret.'));
    return;
  }
  next();
}
