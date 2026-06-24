import { Router, Request, Response, NextFunction } from 'express';
import { z } from 'zod';
import { validationPipe } from '../../middleware/validationPipe';
import { AppError } from '../../shared/errors';
import { discoveryRegistry } from './DiscoveryRegistry';

const router = Router();

function discoveryAdminGuard(req: Request, _res: Response, next: NextFunction): void {
  const expected = process.env.DISCOVERY_ADMIN_SECRET?.trim();
  if (!expected) {
    next(new AppError(503, 'DISCOVERY_ADMIN_NOT_CONFIGURED', 'DISCOVERY_ADMIN_SECRET is not configured.'));
    return;
  }
  const provided = req.headers['x-discovery-admin-secret'];
  if (typeof provided !== 'string' || provided !== expected) {
    next(new AppError(401, 'DISCOVERY_ADMIN_FORBIDDEN', 'Invalid discovery admin secret.'));
    return;
  }
  next();
}

const registerSchema = z.object({
  tenantCode: z.string().min(2).max(32),
  displayName: z.string().min(1).max(200),
  apiBaseUrl: z.string().url(),
  tenantId: z.string().min(1),
  customerId: z.string().min(1),
  organizationId: z.string().min(1),
  outletId: z.string().min(1),
  cognitoRegion: z.string().optional(),
  cognitoUserPoolId: z.string().optional(),
  cognitoAppClientId: z.string().optional(),
  isActive: z.boolean().optional().default(true),
  analyzePlateEnabled: z.boolean().optional().default(false),
  analyzeBodyEnabled: z.boolean().optional().default(false),
});

/** GET /api/v1/discovery/health — global discovery hub heartbeat */
router.get('/health', (_req, res) => {
  res.status(200).json({
    status: 'ok',
    service: 'carwash-discovery',
    tenantCount: discoveryRegistry.list().length,
    timestamp: new Date().toISOString(),
  });
});

/** GET /api/v1/discovery/tenants — public catalog (display names only) */
router.get('/tenants', (_req, res) => {
  const tenants = discoveryRegistry.list().map((t) => ({
    tenantCode: t.tenantCode,
    displayName: t.displayName,
  }));
  res.status(200).json({ tenants });
});

/** GET /api/v1/discovery/tenants/:tenantCode — resolve tenant URLs + Cognito metadata */
router.get('/tenants/:tenantCode', (req, res, next) => {
  try {
    const profile = discoveryRegistry.resolve(req.params.tenantCode as string);
    if (!profile) {
      res.status(404).json({
        code: 'TENANT_NOT_FOUND',
        message: 'No active tenant matches that code.',
      });
      return;
    }
    res.status(200).json(profile);
  } catch (err) {
    next(err);
  }
});

/** POST /api/v1/discovery/tenants — IT registers or updates a tenant mapping */
router.post(
  '/tenants',
  discoveryAdminGuard,
  validationPipe(registerSchema),
  (req, res) => {
    const record = discoveryRegistry.upsert({
      ...req.body,
      isActive: req.body.isActive ?? true,
    });
    res.status(201).json(record);
  },
);

/** GET /api/v1/discovery/onboarding-qr/:tenantCode — QR JSON template for IT printing */
router.get('/onboarding-qr/:tenantCode', (req, res) => {
  const profile = discoveryRegistry.resolve(req.params.tenantCode as string);
  if (!profile) {
    res.status(404).json({ code: 'TENANT_NOT_FOUND', message: 'Unknown tenant code.' });
    return;
  }
  const hub =
    process.env.DISCOVERY_PUBLIC_HUB_URL?.trim()?.replace(/\/+$/, '') ||
    `${req.protocol}://${req.get('host')}`;
  res.status(200).json({
    v: 1,
    type: 'carwash-onboarding',
    discoveryHubUrl: hub,
    tenantCode: profile.tenantCode,
  });
});

export const DiscoveryRouter = router;
