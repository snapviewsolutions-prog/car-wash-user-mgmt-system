import { Router, Request, Response, NextFunction } from 'express';
import { CustomerService } from './CustomerService';
import { authGuard } from '../../middleware/authGuard';
import { roleGuard } from '../../middleware/roleGuard';
import { tenantIsolationMiddleware } from '../../middleware/tenantIsolation';
import { validationPipe } from '../../middleware/validationPipe';
import { z } from 'zod';

const customerService = new CustomerService();
const router = Router();

const plateQuerySchema = z.object({
  plateNumber: z.string().regex(/^[A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}$/),
});

/**
 * GET /api/v1/customers/lookup?plateNumber=KA-01-AB-1234
 */
router.get(
  '/lookup',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const parsed = plateQuerySchema.safeParse({ plateNumber: req.query.plateNumber });
      if (!parsed.success) {
        res.status(422).json({
          code: 'VALIDATION_ERROR',
          message: 'Invalid or missing plateNumber query parameter.',
        });
        return;
      }

      const hit = await customerService.lookup(parsed.data.plateNumber, req.user!.outletId);
      res.status(200).json(hit);
    } catch (err) {
      next(err);
    }
  },
);

const consentSchema = z.object({
  marketingConsent: z.boolean(),
  dataRetentionConsent: z.boolean(),
});

/**
 * GET /api/v1/customers/:customerId/export
 *
 * Requirement 19.1: GDPR Data Portability. Exports all customer data as JSON.
 */
router.get(
  '/:customerId/export',
  authGuard,
  roleGuard('ORG_ADMIN'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const customerId = req.params.customerId as string;
      const result = await customerService.exportData(customerId);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  }
);

/**
 * POST /api/v1/customers/:customerId/anonymise
 *
 * Requirement 19.2: GDPR Right to Be Forgotten. Anonymise personal fields.
 */
router.post(
  '/:customerId/anonymise',
  authGuard,
  roleGuard('ORG_ADMIN'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const customerId = req.params.customerId as string;
      const userId = req.user!.userId;
      const ipAddress = req.ip || '127.0.0.1';

      const result = await customerService.initiateAnonymisation(customerId, userId, ipAddress);
      res.status(200).json({ success: true, message: 'Customer successfully anonymised.', customer: result });
    } catch (err) {
      next(err);
    }
  }
);

/**
 * PUT /api/v1/customers/:customerId/consent
 */
router.put(
  '/:customerId/consent',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  validationPipe(consentSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const customerId = req.params.customerId as string;
      const flags = {
        ...req.body,
        updatedAt: require('../../repositories/InMemoryDb').createTimestamp(),
      };

      const result = await customerService.updateConsent(customerId, flags);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  }
);

export const CustomerRouter = router;
