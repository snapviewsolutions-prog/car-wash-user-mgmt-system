import { ImageCategory } from '@carwash/shared';
import { inProcessAIQueue } from './InProcessAIQueue';

export interface AIJobPayload {
  imageId: string;
  washId: string;
  imageCategory: ImageCategory;
  storageUri: string;
  segmentId?: string;
}

export class AIQueueAdapter {
  /** Test tracker to verify enqueuing operations in properties and integration tests */
  public static enqueuedJobs: AIJobPayload[] = [];

  /**
   * Enqueues an AI image processing job (in-process; no Redis).
   *
   * Requirement 11.2: Enqueue an AI processing job upon confirmed image upload.
   */
  async enqueueJob(payload: AIJobPayload): Promise<void> {
    AIQueueAdapter.enqueuedJobs.push(payload);

    if (process.env.NODE_ENV === 'test') {
      return;
    }

    inProcessAIQueue.enqueue(payload);
    console.log(`[AIQueueAdapter] Job enqueued for image: ${payload.imageId}`);
  }
}

export const aiQueueAdapterInstance = new AIQueueAdapter();
