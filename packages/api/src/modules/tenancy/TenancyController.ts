import { Router, Request, Response, NextFunction } from 'express';
import { z } from 'zod';
import { validationPipe } from '../../middleware/validationPipe';
import { authGuard } from '../../middleware/authGuard';
import { tenancyService } from './TenancyService';
import { AppError } from '../../shared/errors';

const router = Router();
const tenancyServiceInstance = tenancyService;

function onboardingTokenGuard(req: Request, _res: Response, next: NextFunction): void {
  const expected = process.env.TENANCY_ONBOARDING_TOKEN?.trim();
  if (!expected) {
    next(new AppError(503, 'ONBOARDING_NOT_CONFIGURED', 'TENANCY_ONBOARDING_TOKEN is not configured.'));
    return;
  }
  const provided = req.headers['x-onboarding-token'];
  if (typeof provided !== 'string' || provided !== expected) {
    next(new AppError(401, 'ONBOARDING_FORBIDDEN', 'Invalid onboarding token.'));
    return;
  }
  next();
}

const bootstrapSchema = z.object({
  customerId: z.string().min(1).max(64),
  tenantId: z.string().min(1),
  organizationId: z.string().min(1),
  outletId: z.string().min(1),
  displayName: z.string().min(1).max(200),
  contactPhone: z.string().regex(/^\d{10}$/),
});

const enrollSchema = z.object({
  customerId: z.string().min(1),
  tenantId: z.string().min(1),
  deviceFingerprint: z.string().min(8).max(512),
  biometricEnabled: z.boolean().optional().default(false),
});

/**
 * POST /api/v1/tenancy/bootstrap — guarded by onboarding token (P4.2).
 */
router.post(
  '/bootstrap',
  onboardingTokenGuard,
  validationPipe(bootstrapSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const customer = await tenancyServiceInstance.bootstrapTenant({
        ...req.body,
        actorUserId: 'ONBOARDING',
        ipAddress: req.ip || '127.0.0.1',
      });
      res.status(201).json(customer);
    } catch (err) {
      next(err);
    }
  },
);

/**
 * POST /api/v1/tenancy/enroll-device — authenticated device bind (P4.3).
 */
router.post(
  '/enroll-device',
  authGuard,
  validationPipe(enrollSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const result = await tenancyServiceInstance.enrollDevice({
        ...req.body,
        userId: req.user!.userId,
        ipAddress: req.ip || '127.0.0.1',
      });
      res.status(201).json(result);
    } catch (err) {
      next(err);
    }
  },
);

/**
 * POST /api/v1/tenancy/enroll-device/public — first-launch before auth (installation flow).
 */
router.post(
  '/enroll-device/public',
  validationPipe(enrollSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const onboarding = process.env.TENANCY_ONBOARDING_TOKEN?.trim();
      const header = req.headers['x-onboarding-token'];
      if (!onboarding || header !== onboarding) {
        res.status(401).json({ code: 'ONBOARDING_FORBIDDEN', message: 'Invalid onboarding token.' });
        return;
      }
      const result = await tenancyServiceInstance.enrollDevice({
        ...req.body,
        ipAddress: req.ip || '127.0.0.1',
      });
      res.status(201).json(result);
    } catch (err) {
      next(err);
    }
  },
);

export const TenancyRouter = router;
