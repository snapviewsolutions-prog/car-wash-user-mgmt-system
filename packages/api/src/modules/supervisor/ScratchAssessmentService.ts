import { AuthContext } from '../../middleware/authGuard';
import { AppError } from '../../shared/errors';
import { tenantPolicyServiceInstance } from '../../services/TenantPolicyService';

export interface ScratchAssessmentResult {
  severity: 'none' | 'mild' | 'moderate' | 'severe';
  confidence: number;
  overlayFlags: string[];
  modelId: string;
  raw?: Record<string, unknown>;
}

/**
 * Placeholder scratch assessment — no Hugging Face calls.
 * Requires tenant analyzeBodyEnabled; wire a real model when ready.
 */
export class ScratchAssessmentService {
  async assessFromImageBuffer(
    _imageBuffer: Buffer,
    auth: AuthContext,
  ): Promise<ScratchAssessmentResult> {
    const policy = await tenantPolicyServiceInstance.getForAuth(auth);
    if (!policy.analyzeBodyEnabled) {
      throw new AppError(
        403,
        'ANALYZE_BODY_DISABLED',
        'Body analysis is disabled for this tenant.',
      );
    }

    return {
      severity: 'none',
      confidence: 0,
      overlayFlags: [],
      modelId: 'stub-scratch-v1',
      raw: { stub: true },
    };
  }
}

export const scratchAssessmentServiceInstance = new ScratchAssessmentService();
