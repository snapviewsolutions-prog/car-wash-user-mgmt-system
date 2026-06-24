import { Router, Request, Response, NextFunction } from 'express';
import { stubPlateRecognizerAdapterInstance } from '../../adapters/plate/StubPlateRecognizerAdapter';
import type { PlateView } from '../../adapters/plate/PlateRecognizerAdapter';
import { tenantPolicyServiceInstance } from '../../services/TenantPolicyService';
import { AppError } from '../../shared/errors';
import { authGuard } from '../../middleware/authGuard';
import { roleGuard } from '../../middleware/roleGuard';
import { validationPipe } from '../../middleware/validationPipe';
import { z } from 'zod';

const router = Router();

async function assertPlateAnalysisAllowed(req: Request): Promise<void> {
  const policy = await tenantPolicyServiceInstance.getForAuth(req.user!);
  if (!policy.analyzePlateEnabled) {
    throw new AppError(
      403,
      'ANALYZE_PLATE_DISABLED',
      'Plate analysis is disabled for this tenant. Enter the plate manually.',
    );
  }
}

const recognizeSchema = z.object({
  imageBase64: z.string().min(1).optional(),
  view: z.enum(['front', 'back']).optional(),
});

function bufferFromRequest(req: Request): Buffer | null {
  if (Buffer.isBuffer(req.body) && req.body.length > 0) {
    return req.body as Buffer;
  }
  const b64 = typeof req.body?.imageBase64 === 'string' ? req.body.imageBase64 : '';
  if (!b64) return null;
  return Buffer.from(b64.replace(/^data:image\/\w+;base64,/, ''), 'base64');
}

/**
 * POST /api/v1/plates/recognize?view=front|back
 * Accepts JSON `{ imageBase64 }` or raw multipart image body (P6.2).
 */
router.post(
  '/recognize',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      await assertPlateAnalysisAllowed(req);
      const view = (req.query.view as PlateView | undefined) ?? req.body?.view;
      const buf = bufferFromRequest(req);
      if (!buf) {
        const parsed = recognizeSchema.safeParse(req.body);
        if (!parsed.success || !parsed.data.imageBase64) {
          res.status(422).json({ code: 'VALIDATION_ERROR', message: 'imageBase64 or image body required.' });
          return;
        }
        const result = await stubPlateRecognizerAdapterInstance.recognizePlateDemo(parsed.data.view);
        res.status(200).json(result);
        return;
      }

      const result = await stubPlateRecognizerAdapterInstance.recognizePlateDemo(view);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/recognize/json',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  validationPipe(
    z.object({
      imageBase64: z.string().min(1),
      view: z.enum(['front', 'back']).optional(),
    }),
  ),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      await assertPlateAnalysisAllowed(req);
      const result = await stubPlateRecognizerAdapterInstance.recognizePlateDemo(req.body.view);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

export const PlateRouter = router;
