import { ImageRepository } from '../../modules/image/ImageRepository';
import type { AIJobPayload } from './AIQueueAdapter';
import { processAIJobWithRetries } from './AIJobProcessor';

interface QueuedJob {
  payload: AIJobPayload;
}

const DEFAULT_CONCURRENCY = 2;
const RATE_LIMIT_MAX = 10;
const RATE_LIMIT_WINDOW_MS = 60_000;

class InProcessAIQueueClass {
  private pending: QueuedJob[] = [];
  private active = 0;
  private draining = false;
  /** Jobs that exhausted retries (in-memory DLQ). */
  readonly deadLetter: Array<AIJobPayload & { error: string; failedAt: string }> = [];

  private get concurrency(): number {
    const n = Number(process.env.AI_QUEUE_CONCURRENCY ?? DEFAULT_CONCURRENCY);
    return Number.isFinite(n) && n > 0 ? Math.floor(n) : DEFAULT_CONCURRENCY;
  }

  private get rateLimitMax(): number {
    const n = Number(process.env.HF_RATE_LIMIT_MAX ?? RATE_LIMIT_MAX);
    return Number.isFinite(n) && n > 0 ? Math.floor(n) : RATE_LIMIT_MAX;
  }

  private get rateLimitWindowMs(): number {
    const n = Number(process.env.HF_RATE_LIMIT_WINDOW_MS ?? RATE_LIMIT_WINDOW_MS);
    return Number.isFinite(n) && n > 0 ? Math.floor(n) : RATE_LIMIT_WINDOW_MS;
  }

  private recentStarts: number[] = [];

  enqueue(payload: AIJobPayload): void {
    this.pending.push({ payload });
    void this.drain();
  }

  private async waitForRateLimit(): Promise<void> {
    const now = Date.now();
    this.recentStarts = this.recentStarts.filter((t) => now - t < this.rateLimitWindowMs);
    if (this.recentStarts.length < this.rateLimitMax) {
      this.recentStarts.push(now);
      return;
    }
    const oldest = this.recentStarts[0]!;
    const waitMs = this.rateLimitWindowMs - (now - oldest) + 10;
    await new Promise((r) => setTimeout(r, waitMs));
    await this.waitForRateLimit();
  }

  private async drain(): Promise<void> {
    if (this.draining) return;
    this.draining = true;

    while (this.pending.length > 0 && this.active < this.concurrency) {
      const job = this.pending.shift();
      if (!job) break;

      this.active++;
      void this.runJob(job).finally(() => {
        this.active--;
        void this.drain();
      });
    }

    this.draining = false;
  }

  private async runJob(job: QueuedJob): Promise<void> {
    const { payload } = job;
    await this.waitForRateLimit();

    const imageRepository = new ImageRepository();

    try {
      await processAIJobWithRetries(payload, async (failedPayload, error) => {
        this.deadLetter.push({
          ...failedPayload,
          error: error.message,
          failedAt: new Date().toISOString(),
        });
        const imageRecord = await imageRepository.findById(failedPayload.imageId);
        if (imageRecord) {
          await imageRepository.update(failedPayload.imageId, { processingStatus: 'failed' });
        }
        console.error(
          `[InProcessAIQueue] Job failed after retries for image ${failedPayload.imageId}: ${error.message}`,
        );
      });
      console.log(`[InProcessAIQueue] Completed AI analysis for image ${payload.imageId}`);
    } catch {
      // Final failure already handled in onFinalFailure
    }
  }
}

export const inProcessAIQueue = new InProcessAIQueueClass();
