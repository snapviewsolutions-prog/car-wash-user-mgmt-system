import { Router, Request, Response, NextFunction } from 'express';
import { ReportService } from './ReportService';
import { authGuard } from '../../middleware/authGuard';
import { roleGuard } from '../../middleware/roleGuard';
import { tenantIsolationMiddleware } from '../../middleware/tenantIsolation';

const reportService = new ReportService();
const router = Router();

type RangeOk = { ok: true; outletId: string; startDate: Date; endDate: Date };
type RangeErr = { ok: false; status: number; body: { code: string; message: string } };

function parseOutletAndRange(req: Request): RangeOk | RangeErr {
  const outletId = (req.query.outletId as string) || req.user!.outletId;
  const startDateStr = req.query.startDate as string;
  const endDateStr = req.query.endDate as string;

  if (!startDateStr || !endDateStr) {
    return {
      ok: false,
      status: 400,
      body: { code: 'BAD_REQUEST', message: 'startDate and endDate query parameters are required.' },
    };
  }

  const startDate = new Date(startDateStr);
  const endDate = new Date(endDateStr);

  return { ok: true, outletId, startDate, endDate };
}

router.get(
  '/transactions',
  authGuard,
  roleGuard('SUPERVISOR'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const parsed = parseOutletAndRange(req);
      if (!parsed.ok) {
        res.status(parsed.status).json(parsed.body);
        return;
      }
      const { outletId, startDate, endDate } = parsed;
      const page = parseInt(req.query.page as string, 10) || 1;
      const pageSize = parseInt(req.query.pageSize as string, 10) || 50;

      const result = await reportService.listCompletedTransactions(
        outletId,
        startDate,
        endDate,
        page,
        pageSize,
      );
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/revenue',
  authGuard,
  roleGuard('SUPERVISOR'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const parsed = parseOutletAndRange(req);
      if (!parsed.ok) {
        res.status(parsed.status).json(parsed.body);
        return;
      }

      const { outletId, startDate, endDate } = parsed;
      const result = await reportService.getRevenueSummary(outletId, startDate, endDate);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/pdf',
  authGuard,
  roleGuard('OUTLET_MANAGER'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const parsed = parseOutletAndRange(req);
      if (!parsed.ok) {
        res.status(parsed.status).json(parsed.body);
        return;
      }

      const { outletId, startDate, endDate } = parsed;
      const { pdfBuffer, fileName } = await reportService.exportPdf(outletId, startDate, endDate);

      res.writeHead(200, {
        'Content-Type': 'application/pdf',
        'Content-Disposition': `attachment; filename="${fileName}"`,
        'Content-Length': pdfBuffer.length,
      });

      res.end(pdfBuffer);
    } catch (err) {
      next(err);
    }
  },
);

export const ReportRouter = router;
