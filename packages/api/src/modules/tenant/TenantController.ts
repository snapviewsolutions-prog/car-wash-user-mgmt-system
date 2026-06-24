import { Router, Request, Response, NextFunction } from 'express';
import { authGuard } from '../../middleware/authGuard';
import { tenantPolicyServiceInstance } from '../../services/TenantPolicyService';

const router = Router();

/** GET /api/v1/tenant/features — tenant policy for authenticated user */
router.get(
  '/features',
  authGuard,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const features = await tenantPolicyServiceInstance.getForAuth(req.user!);
      res.status(200).json(features);
    } catch (err) {
      next(err);
    }
  },
);

export const TenantRouter = router;
