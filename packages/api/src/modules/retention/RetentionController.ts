import { Router, Request, Response, NextFunction } from 'express';
import { authGuard } from '../../middleware/authGuard';
import { roleGuard } from '../../middleware/roleGuard';
import { retentionServiceInstance } from './RetentionService';

const router = Router();

/** P8.3 — EventBridge/cron may call with shared secret instead of org-admin JWT. */
function retentionSchedulerAuth(req: Request, res: Response, next: NextFunction): void {
  const secret = process.env.RETENTION_SCHEDULER_SECRET?.trim();
  const header = req.header('X-Retention-Scheduler-Secret');
  if (secret && header === secret) {
    next();
    return;
  }
  authGuard(req, res, (err?: unknown) => {
    if (err) {
      next(err);
      return;
    }
    roleGuard('ORG_ADMIN')(req, res, next);
  });
}

router.post(
  '/reconcile',
  retentionSchedulerAuth,
  async (_req: Request, res: Response, next: NextFunction) => {
    try {
      const archived = await retentionServiceInstance.processExpiredImages();
      const reconciled = await retentionServiceInstance.reconcileOrphans();
      res.status(200).json({ ...archived, reconciled });
    } catch (err) {
      next(err);
    }
  },
);

export const RetentionRouter = router;
