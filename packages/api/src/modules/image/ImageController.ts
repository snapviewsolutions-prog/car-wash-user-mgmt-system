import { Router, Request, Response, NextFunction } from 'express';
import { ImageService } from './ImageService';
import { authGuard } from '../../middleware/authGuard';
import { roleGuard } from '../../middleware/roleGuard';
import { tenantIsolationMiddleware } from '../../middleware/tenantIsolation';
import { validationPipe } from '../../middleware/validationPipe';
import { z } from 'zod';

const imageService = new ImageService();
const router = Router();

const uploadSchema = z.object({
  washId: z.string(),
  customerId: z.string(),
  imageCategory: z.enum(['onboarding', 'pre-wash', 'post-wash', 'damage-evidence'] as const),
  checksum: z.string(),
  fileName: z.string(),
  fileBase64: z.string(), // Client transfers image buffer encoded in base64 format for security
});

/**
 * POST /api/v1/images/upload
 *
 * Requirement 11.1: Triggers image capture and verifies checksum.
 */
router.post(
  '/upload',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  validationPipe(uploadSchema),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const { washId, customerId, imageCategory, checksum, fileName, fileBase64 } = req.body;
      const buffer = Buffer.from(fileBase64, 'base64');

      const result = await imageService.uploadImage(
        { washId, customerId, imageCategory, checksum },
        buffer,
        fileName,
        req.user!
      );

      res.status(201).json(result);
    } catch (err) {
      next(err);
    }
  }
);

/**
 * DELETE /api/v1/images/:imageId
 *
 * Requirement 12.4: Soft-delete metadata from active database.
 * Requirement 12.5: Damage Evidence images cannot be deleted (returns HTTP 403).
 */
router.delete(
  '/:imageId',
  authGuard,
  roleGuard('SERVICE_AGENT'),
  tenantIsolationMiddleware,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const imageId = req.params.imageId as string;
      const ipAddress = req.ip || '127.0.0.1';

      const result = await imageService.softDeleteImage(imageId, req.user!, ipAddress);
      res.status(200).json({ success: true, message: 'Image soft-deleted successfully.', record: result });
    } catch (err) {
      next(err);
    }
  }
);

export const ImageRouter = router;
