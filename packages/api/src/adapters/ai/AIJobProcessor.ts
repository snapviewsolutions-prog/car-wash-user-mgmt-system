import { ImageRepository } from '../../modules/image/ImageRepository';
import { createTimestamp } from '../../repositories/InMemoryDb';
import { AiMetadataStore } from './AiMetadataStore';
import { stubBodyAnalysisAdapterInstance } from './StubBodyAnalysisAdapter';
import type { AIJobPayload } from './AIQueueAdapter';

const bodyAdapter = stubBodyAnalysisAdapterInstance;
const metadataStore = new AiMetadataStore();
const imageRepository = new ImageRepository();

const MAX_ATTEMPTS = 5;
const BASE_DELAY_MS = 1000;

function backoffDelayMs(attempt: number): number {
  return BASE_DELAY_MS * 2 ** (attempt - 1);
}

/**
 * Runs stub body analysis for one enqueued image job (no external AI).
 */
export async function processAIJob(payload: AIJobPayload): Promise<void> {
  const { imageId, imageCategory, storageUri, segmentId } = payload;

  const analysis = await bodyAdapter.analyzeObject(storageUri, imageCategory, segmentId);

  const imageRecord = await imageRepository.findById(imageId);
  if (!imageRecord) {
    throw new Error(`ImageRecord ${imageId} not found.`);
  }

  const metaUri = await metadataStore.writeCaption({
    storageUri,
    imageId,
    washId: payload.washId,
    caption: analysis,
  });

  await imageRepository.update(imageId, {
    processingStatus: 'completed',
    confidenceScore: analysis.confidence,
    processingTimestamp: createTimestamp(),
    carNumber: analysis.carNumber,
    carType: analysis.carType,
    carColor: analysis.carColor,
    carMakeModel: analysis.carMakeModel,
    visibleDamage: analysis.visibleDamage,
    qualitySummary: analysis.qualitySummary,
    interiorItems: analysis.interiorItems,
    modelVersion: metaUri ? `stub-body+${metaUri}` : 'stub-body-v1',
  });
}

export async function processAIJobWithRetries(
  payload: AIJobPayload,
  onFinalFailure?: (payload: AIJobPayload, error: Error) => Promise<void>,
): Promise<void> {
  let lastError: Error | undefined;

  for (let attempt = 1; attempt <= MAX_ATTEMPTS; attempt++) {
    try {
      await processAIJob(payload);
      return;
    } catch (err: unknown) {
      lastError = err instanceof Error ? err : new Error(String(err));
      if (attempt < MAX_ATTEMPTS) {
        await new Promise((r) => setTimeout(r, backoffDelayMs(attempt)));
      }
    }
  }

  if (lastError && onFinalFailure) {
    await onFinalFailure(payload, lastError);
  }
  throw lastError ?? new Error('AI job failed');
}
