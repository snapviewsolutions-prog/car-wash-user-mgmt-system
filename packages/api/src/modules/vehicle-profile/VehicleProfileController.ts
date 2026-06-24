import { Router, Request, Response, NextFunction } from 'express';
import { z } from 'zod';
import { authGuard } from '../../middleware/authGuard';
import { roleGuard } from '../../middleware/roleGuard';
import { tenantIsolationMiddleware } from '../../middleware/tenantIsolation';
import { validationPipe } from '../../middleware/validationPipe';
import { VehicleProfileService } from './VehicleProfileService';

const service = new VehicleProfileService();
const router = Router();

const plateSchema = z.object({
  plateNumber: z.string().min(3),
});

router.get(
  '/vehicles/by-plate',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const parsed = plateSchema.safeParse({ plateNumber: req.query.plateNumber });
      if (!parsed.success) {
        res.status(422).json({ code: 'VALIDATION_ERROR', message: 'plateNumber query required.' });
        return;
      }
      const result = await service.getByPlate(parsed.data.plateNumber, req.user!);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/vehicle-profiles',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  validationPipe(plateSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const profile = await service.createPlaceholder(req.body.plateNumber, req.user!);
      res.status(201).json(profile);
    } catch (err) {
      next(err);
    }
  },
);

export const VehicleProfileRouter = router;
