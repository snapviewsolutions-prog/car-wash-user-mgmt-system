import { Router, Request, Response, NextFunction } from 'express';
import { z } from 'zod';
import { authGuard } from '../../middleware/authGuard';
import { roleGuard } from '../../middleware/roleGuard';
import { tenantIsolationMiddleware } from '../../middleware/tenantIsolation';
import { validationPipe } from '../../middleware/validationPipe';
import { notificationServiceInstance } from './NotificationService';

const router = Router();

const webhookSchema = z.object({
  attemptId: z.string(),
  status: z.enum(['queued', 'sent', 'delivered', 'failed']),
  providerMessageId: z.string().optional(),
});

router.get(
  '/supervisor-callback-queue',
  authGuard,
  roleGuard('SUPERVISOR'),
  tenantIsolationMiddleware,
  (_req: Request, res: Response) => {
    res.status(200).json({ tasks: notificationServiceInstance.listSupervisorCallbacks() });
  },
);

router.post(
  '/webhook/delivery',
  validationPipe(webhookSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const secret = process.env.MESSAGING_WEBHOOK_SECRET;
      if (secret && req.headers['x-messaging-secret'] !== secret) {
        res.status(401).json({ code: 'UNAUTHORIZED' });
        return;
      }
      await notificationServiceInstance.handleDeliveryWebhook(req.body);
      res.status(200).json({ ok: true });
    } catch (err) {
      next(err);
    }
  },
);

export const NotificationRouter = router;
