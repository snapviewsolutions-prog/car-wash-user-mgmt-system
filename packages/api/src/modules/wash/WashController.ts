import { Router, Request, Response, NextFunction } from 'express';
import { EventEmitter } from 'events';
import { WashService } from './WashService';
import { authGuard } from '../../middleware/authGuard';
import { roleGuard } from '../../middleware/roleGuard';
import { tenantIsolationMiddleware } from '../../middleware/tenantIsolation';
import { validationPipe } from '../../middleware/validationPipe';
import { authAllowQueryBearer } from '../../middleware/authAllowQueryBearer';
import { z } from 'zod';
import { WashStatus, PaymentMethod } from '@carwash/shared';
import { notificationServiceInstance } from '../notification/NotificationService';

const washService = new WashService();
const router = Router();
export const washEvents = new EventEmitter();

const createWashSchema = z.object({
  plateNumber: z.string().regex(/^[A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}$/),
  vehicleCategory: z.enum(['2-Wheeler', 'Hatchback', 'Sedan', 'SUV', 'MPV'] as const),
  serviceType: z.enum(['Full Wash', 'Body Wash'] as const),
  customerName: z.string().optional(),
  customerPhone: z.string().regex(/^[0-9]{10}$/).optional(),
  remarks: z.string().optional(),
  deliveryDeadlineTime: z
    .string()
    .regex(/^([01]?[0-9]|2[0-3]):[0-5][0-9]$/)
    .optional(),
});

const transitionStatusSchema = z.object({
  status: z.enum(['Pending', 'In-Progress', 'Completed', 'Cancelled'] as const),
  paymentMethod: z.enum(['Cash', 'UPI'] as const).optional(),
  amountPaid: z.number().min(0).optional(),
  remarks: z.string().optional(),
});

const patchRemarksSchema = z.object({
  remarks: z.string(),
});

router.get(
  '/stream',
  authAllowQueryBearer,
  tenantIsolationMiddleware,
  (req: Request, res: Response) => {
    res.writeHead(200, {
      'Content-Type': 'text/event-stream',
      'Cache-Control': 'no-cache',
      Connection: 'keep-alive',
    });

    res.write('retry: 10000\n\n');

    const user = req.user!;
    const listener = (event: { outletId: string; wash: unknown }) => {
      if (user.role === 'SUPER_ADMIN' || event.outletId === user.outletId) {
        res.write(`data: ${JSON.stringify(event.wash)}\n\n`);
      }
    };

    washEvents.on('washUpdated', listener);

    req.on('close', () => {
      washEvents.off('washUpdated', listener);
      res.end();
    });
  },
);

router.post(
  '/',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  validationPipe(createWashSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const result = await washService.createWash(req.body, req.user!);
      washEvents.emit('washUpdated', { outletId: result.outletId, wash: result });
      res.status(201).json(result);
    } catch (err) {
      next(err);
    }
  },
);

router.patch(
  '/:washId',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  validationPipe(patchRemarksSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const washId = req.params.washId as string;
      const result = await washService.patchRemarks(washId, req.body.remarks, req.user!);
      washEvents.emit('washUpdated', { outletId: result.outletId, wash: result });
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/:washId/notify',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const washId = req.params.washId as string;
      const ip = (req.ip as string) || '127.0.0.1';
      const result = await notificationServiceInstance.notifyNow(
        washId,
        req.user!.userId,
        req.user!.outletId,
        ip,
      );
      washEvents.emit('washUpdated', { outletId: result.outletId, wash: result });
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

router.put(
  '/:washId/status',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  validationPipe(transitionStatusSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const washId = req.params.washId as string;
      const { status, paymentMethod, amountPaid, remarks } = req.body as {
        status: WashStatus;
        paymentMethod?: PaymentMethod;
        amountPaid?: number;
        remarks?: string;
      };
      const ipAddress = (req.ip as string) || '127.0.0.1';

      const payment =
        paymentMethod !== undefined && amountPaid !== undefined
          ? { paymentMethod, amountPaid }
          : undefined;

      const result = await washService.transitionStatus(
        washId,
        status,
        payment,
        remarks,
        req.user!,
        ipAddress,
      );

      washEvents.emit('washUpdated', { outletId: result.outletId, wash: result });

      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/queue',
  authGuard,
  roleGuard('READ_ONLY_AUDITOR'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const outletId = (req.query.outletId as string) || req.user!.outletId;
      const page = parseInt(req.query.page as string, 10) || 1;
      const pageSize = parseInt(req.query.pageSize as string, 10) || 50;

      const result = await washService.getQueue(outletId, { page, pageSize });
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/:washId',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const washId = req.params.washId as string;
      const detail = await washService.getWashDetail(washId, req.user!);
      res.status(200).json(detail);
    } catch (err) {
      next(err);
    }
  },
);

export const WashRouter = router;
