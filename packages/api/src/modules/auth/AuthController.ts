import { Router, Request, Response, NextFunction } from 'express';
import { AuthService } from './AuthService';
import { validationPipe } from '../../middleware/validationPipe';
import { authGuard } from '../../middleware/authGuard';
import { provisioningSecretGuard } from '../../middleware/provisioningSecretGuard';
import { z } from 'zod';
import { ROLE_HIERARCHY, Role } from '@carwash/shared';

const authService = new AuthService();
const router = Router();

const provisionSchema = z.object({
  cognitoSub: z.string().min(1),
  email: z.string().email(),
  displayName: z.string().min(1).max(200),
  tenantId: z.string().min(1),
  organizationId: z.string().min(1),
  outletId: z.string().min(1),
  customerId: z.string().min(1).optional(),
  role: z.enum(ROLE_HIERARCHY as unknown as [Role, ...Role[]]),
});

const loginSchema = z.object({
  email: z.string().email(),
  password: z.string().min(5),
});

const refreshSchema = z.object({
  refreshToken: z.string(),
});

const kioskPinSchema = z.object({
  accessPin: z.string().min(1),
});

/**
 * POST /api/v1/auth/internal/provision-user — Cognito `sub` → users row (Lambda / admin job).
 * Guarded by `X-Provisioning-Secret` (Part P1.4).
 */
router.post(
  '/internal/provision-user',
  provisioningSecretGuard,
  validationPipe(provisionSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const user = await authService.provisionCognitoUser(req.body);
      res.status(201).json(user);
    } catch (err) {
      next(err);
    }
  },
);

/**
 * POST /api/v1/auth/kiosk — PIN unlock for shared terminals (PIN from env).
 */
router.post(
  '/kiosk',
  validationPipe(kioskPinSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const ipAddress = req.ip || '127.0.0.1';
      const result = await authService.kioskLogin(req.body.accessPin, ipAddress);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

/**
 * POST /api/v1/auth/login
 *
 * Requirement 2.1: Authenticates users and issues JWTs.
 */
router.post(
  '/login',
  validationPipe(loginSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const { email, password } = req.body;
      const ipAddress = req.ip || '127.0.0.1';

      const result = await authService.loginWithPassword(email, password, ipAddress);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  }
);

/**
 * POST /api/v1/auth/refresh
 *
 * Requirement 2.4: Supports access token refresh.
 */
router.post(
  '/refresh',
  validationPipe(refreshSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const { refreshToken } = req.body;
      const result = await authService.refreshToken(refreshToken);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  }
);

/**
 * POST /api/v1/auth/logout
 */
router.post(
  '/logout',
  authGuard,
  validationPipe(refreshSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const { refreshToken } = req.body;
      const userId = req.user!.userId;
      const ipAddress = req.ip || '127.0.0.1';

      await authService.logout(refreshToken, userId, ipAddress);
      res.status(200).json({ success: true, message: 'Logged out successfully.' });
    } catch (err) {
      next(err);
    }
  }
);

export const AuthRouter = router;
