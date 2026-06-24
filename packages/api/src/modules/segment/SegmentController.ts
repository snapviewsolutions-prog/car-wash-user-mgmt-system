import { Router, Request, Response, NextFunction } from 'express';
import { z } from 'zod';
import { VEHICLE_SEGMENT_IDS } from '@carwash/shared';
import { authGuard } from '../../middleware/authGuard';
import { roleGuard } from '../../middleware/roleGuard';
import { tenantIsolationMiddleware } from '../../middleware/tenantIsolation';
import { validationPipe } from '../../middleware/validationPipe';
import { VehicleProfileService } from '../vehicle-profile/VehicleProfileService';
import { CoverageHeuristicService } from '../coverage/CoverageHeuristicService';
import { ImageService } from '../image/ImageService';
import { ImageRepository } from '../image/ImageRepository';

const vehicleProfiles = new VehicleProfileService();
const coverage = new CoverageHeuristicService();
const imageService = new ImageService();
const imageRepository = new ImageRepository();
const router = Router();

const captureSchema = z.object({
  washId: z.string(),
  customerId: z.string(),
  segmentId: z.enum(VEHICLE_SEGMENT_IDS as unknown as [string, ...string[]]),
  checksum: z.string().length(64),
  imageBase64: z.string().min(1),
  width: z.number().optional(),
  height: z.number().optional(),
});

router.get(
  '/segments/:washId/status',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const status = await vehicleProfiles.segmentStatusForWash(req.params.washId as string);
      const complete = VEHICLE_SEGMENT_IDS.every((id) => status[id]);
      res.status(200).json({ segments: status, complete });
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/segments/capture',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  validationPipe(captureSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const { washId, customerId, segmentId, checksum, imageBase64, width, height } = req.body;
      const buf = Buffer.from(String(imageBase64).replace(/^data:image\/\w+;base64,/, ''), 'base64');
      const existing = await imageRepository.findByWashId(washId);
      const priorCaptureMs = existing
        .filter((img) => img.segmentId && !img.isDeleted)
        .map((img) => img.createdAt.toMillis());
      const assessment = coverage.assess(buf, { width, height, priorCaptureMs });
      if (!assessment.passed) {
        res.status(422).json({ code: 'COVERAGE_FAILED', assessment });
        return;
      }

      const record = await imageService.uploadImage(
        {
          washId,
          customerId,
          imageCategory: 'pre-wash',
          checksum,
          segmentId,
        },
        buf,
        `segment-${segmentId}.jpg`,
        req.user!,
      );
      res.status(201).json({ image: record, assessment });
    } catch (err) {
      next(err);
    }
  },
);

export const SegmentRouter = router;
