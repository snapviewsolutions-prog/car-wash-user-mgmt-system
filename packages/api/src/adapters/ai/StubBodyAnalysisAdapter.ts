import type { ImageCategory } from '@carwash/shared';
import type { VlmSegmentCaption } from './HuggingFaceVlmAdapter';

/**
 * Placeholder body/segment analysis — no external AI cost.
 * Replace with HuggingFace or on-device model when analyzeBodyEnabled and keys are configured.
 */
export class StubBodyAnalysisAdapter {
  async analyzeObject(
    _storageUri: string,
    category: ImageCategory,
    segmentName?: string,
  ): Promise<VlmSegmentCaption> {
    return {
      segmentName,
      carNumber: '',
      carType: '',
      carColor: '',
      carMakeModel: '',
      visibleDamage: category === 'damage-evidence' ? '' : '',
      qualitySummary: 'Operator reference capture (analysis disabled).',
      interiorItems: '',
      confidence: 0,
    };
  }
}

export const stubBodyAnalysisAdapterInstance = new StubBodyAnalysisAdapter();
