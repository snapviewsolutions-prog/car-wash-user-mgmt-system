import { Router, Request, Response } from 'express';
import { authGuard } from '../../middleware/authGuard';
import { isSmsConfigured, isWhatsAppConfigured } from '../../adapters/messaging/messagingConfig';

const router = Router();

/** GET /api/v1/messaging/capabilities — client UI (device WhatsApp fallback vs Cloud API). */
router.get('/capabilities', authGuard, (_req: Request, res: Response) => {
  res.status(200).json({
    whatsAppApi: isWhatsAppConfigured(),
    smsApi: isSmsConfigured(),
  });
});

export const MessagingRouter = router;
