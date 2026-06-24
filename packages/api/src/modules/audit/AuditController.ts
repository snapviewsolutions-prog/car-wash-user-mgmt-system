import { Router, Request, Response, NextFunction } from 'express';
import { AuditService } from './AuditService';
import { authGuard } from '../../middleware/authGuard';
import { roleGuard } from '../../middleware/roleGuard';
import { tenantIsolationMiddleware } from '../../middleware/tenantIsolation';

const auditService = new AuditService();
const router = Router();

/**
 * GET /api/v1/audit/logs
 *
 * Requirement 13.4: Support query/filter by outletId, actionType, and dateRange.
 */
router.get(
  '/logs',
  authGuard,
  roleGuard('READ_ONLY_AUDITOR'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const outletId = req.query.outletId as string;
      const actionType = req.query.actionType as string;
      const startDateStr = req.query.startDate as string;
      const endDateStr = req.query.endDate as string;

      const page = parseInt(req.query.page as string) || 1;
      const pageSize = parseInt(req.query.pageSize as string) || 50;

      const startDate = startDateStr ? new Date(startDateStr) : undefined;
      const endDate = endDateStr ? new Date(endDateStr) : undefined;

      const result = await auditService.queryLogs(
        { outletId, actionType, startDate, endDate },
        { page, pageSize }
      );

      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  }
);

export const AuditRouter = router;
