import { CoverageAssessment } from '@carwash/shared';

/**
 * P9.3 — v1 coverage: resolution, laplacian blur proxy, capture-time uniqueness heuristic.
 */
export class CoverageHeuristicService {
  assess(
    imageBuffer: Buffer,
    meta?: { width?: number; height?: number; priorCaptureMs?: number[] },
  ): CoverageAssessment {
    const width = meta?.width ?? 1280;
    const height = meta?.height ?? 720;
    const minDim = Math.min(width, height);

    let blurScore = 0;
    if (imageBuffer.length > 64) {
      let sum = 0;
      const step = Math.max(1, Math.floor(imageBuffer.length / 512));
      for (let i = step; i < imageBuffer.length; i += step) {
        sum += Math.abs(imageBuffer[i] - imageBuffer[i - step]);
      }
      blurScore = sum / (imageBuffer.length / step);
    }

    const resolutionOk = minDim >= 720;
    const blurOk = blurScore >= 8;
    let overlapWarning: string | undefined;
    if (meta?.priorCaptureMs?.length) {
      const now = Date.now();
      const recent = meta.priorCaptureMs.filter((t) => now - t < 5000);
      if (recent.length >= 2) {
        overlapWarning = 'Multiple captures within 5s — possible duplicate angle.';
      }
    }

    const passed = resolutionOk && blurOk && !overlapWarning;
    return {
      passed,
      blurScore,
      width,
      height,
      overlapWarning,
      retryRecommended: !passed,
    };
  }
}

export const coverageHeuristicServiceInstance = new CoverageHeuristicService();
