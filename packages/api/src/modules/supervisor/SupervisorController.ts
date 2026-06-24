import { Router, Request, Response, NextFunction } from 'express';
import { z } from 'zod';
import { authGuard } from '../../middleware/authGuard';
import { roleGuard } from '../../middleware/roleGuard';
import { tenantIsolationMiddleware } from '../../middleware/tenantIsolation';
import { validationPipe } from '../../middleware/validationPipe';
import { SupervisorService } from './SupervisorService';

const service = new SupervisorService();
const router = Router();

const bindSchema = z.object({
  washId: z.string().min(1),
  plateNumber: z.string().min(3),
});

router.post(
  '/wash-sessions/bind-vehicle',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  validationPipe(bindSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const result = await service.bindVehicleToWash(req.body.washId, req.body.plateNumber, req.user!);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/wash-sessions/:washId/scratch-assessment',
  authGuard,
  roleGuard('SUPERVISOR'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const washId = req.params.washId as string;
      const b64 = typeof req.body?.imageBase64 === 'string' ? req.body.imageBase64 : '';
      if (!b64) {
        res.status(422).json({ code: 'VALIDATION_ERROR', message: 'imageBase64 required.' });
        return;
      }
      const buf = Buffer.from(b64.replace(/^data:image\/\w+;base64,/, ''), 'base64');
      const session = await service.runScratchAssessment(washId, buf, req.user!);
      res.status(200).json(session);
    } catch (err) {
      next(err);
    }
  },
);

const signOffSchema = z.object({
  signaturePngBase64: z.string().min(10),
});

router.post(
  '/wash-sessions/:washId/customer-sign-off',
  authGuard,
  roleGuard('SUPERVISOR'),
  tenantIsolationMiddleware,
  validationPipe(signOffSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const result = await service.saveCustomerSignOff(
        req.params.washId as string,
        req.body.signaturePngBase64,
        req.user!,
      );
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

export const SupervisorRouter = router;
