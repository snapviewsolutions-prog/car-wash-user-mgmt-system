import { Router, Request, Response, NextFunction } from 'express';
import { PricingService } from './PricingService';
import { authGuard } from '../../middleware/authGuard';
import { roleGuard } from '../../middleware/roleGuard';
import { tenantIsolationMiddleware } from '../../middleware/tenantIsolation';
import { validationPipe } from '../../middleware/validationPipe';
import { z } from 'zod';

const pricingService = new PricingService();
const router = Router();

/**
 * GET /api/v1/pricing/rules — list active rules for the authenticated user's outlet.
 */
router.get(
  '/rules',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const rules = await pricingService.listOutletRules(req.user!.outletId);
      res.status(200).json({ data: rules });
    } catch (err) {
      next(err);
    }
  },
);

const createRuleSchema = z.object({
  vehicleCategory: z.enum(['2-Wheeler', 'Hatchback', 'Sedan', 'SUV', 'MPV'] as const),
  serviceType: z.enum(['Full Wash', 'Body Wash'] as const),
  price: z.number().min(0),
});

const updateRuleSchema = z.object({
  price: z.number().min(0).optional(),
  isActive: z.boolean().optional(),
});

/**
 * POST /api/v1/pricing/rules
 */
router.post(
  '/rules',
  authGuard,
  roleGuard('ORG_ADMIN'),
  tenantIsolationMiddleware,
  validationPipe(createRuleSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const { vehicleCategory, serviceType, price } = req.body;
      const user = req.user!;
      const ipAddress = req.ip || '127.0.0.1';

      const result = await pricingService.createRule(
        {
          tenantId: user.tenantId,
          organizationId: user.organizationId,
          outletId: user.outletId,
          vehicleCategory,
          serviceType,
          price,
        },
        user.userId,
        ipAddress
      );

      res.status(201).json(result);
    } catch (err) {
      next(err);
    }
  }
);

/**
 * PUT /api/v1/pricing/rules/:ruleId
 */
router.put(
  '/rules/:ruleId',
  authGuard,
  roleGuard('ORG_ADMIN'),
  tenantIsolationMiddleware,
  validationPipe(updateRuleSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const ruleId = req.params.ruleId as string;
      const user = req.user!;
      const ipAddress = req.ip || '127.0.0.1';

      const result = await pricingService.updateRule(ruleId, req.body, user.userId, ipAddress);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  }
);

/**
 * DELETE /api/v1/pricing/rules/:ruleId
 */
router.delete(
  '/rules/:ruleId',
  authGuard,
  roleGuard('ORG_ADMIN'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const ruleId = req.params.ruleId as string;
      const user = req.user!;
      const ipAddress = req.ip || '127.0.0.1';

      await pricingService.deleteRule(ruleId, user.userId, ipAddress);
      res.status(200).json({ success: true, message: 'Pricing rule deleted successfully.' });
    } catch (err) {
      next(err);
    }
  }
);

export const PricingRouter = router;
