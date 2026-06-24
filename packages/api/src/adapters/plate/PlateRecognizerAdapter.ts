import { VehicleCategory } from '@carwash/shared';
import { AppError } from '../../shared/errors';

export type PlateView = 'front' | 'back';

export interface PlateRecognitionResult {
  plate: string;
  confidence: number;
  view?: PlateView;
  /** Best-effort category from provider vehicle metadata when available */
  inferredCategory?: VehicleCategory;
  inferredMakeModel?: string;
  manualOverrideRecommended?: boolean;
}

export class PlateRecognizerAdapter {
  private apiToken: string;
  private apiUrl: string;

  constructor() {
    this.apiToken = process.env.PLATE_RECOGNIZER_TOKEN || 'mock-plate-token';
    this.apiUrl = process.env.PLATE_RECOGNIZER_URL || 'https://api.platerecognizer.com/v1/plate-reader/';
  }

  /**
   * Recognizes plate number from base64 image data.
   *
   * Requirement 5.5: Proxies PlateRecognizer, shielding API tokens from clients.
   */
  async recognizePlate(imageBase64: string, view?: PlateView): Promise<PlateRecognitionResult> {
    if (this.apiToken === 'mock-plate-token' || !imageBase64) {
      const confidence = view === 'back' ? 0.71 : 0.92;
      return {
        plate: view === 'back' ? 'KA-03-MY-9999' : 'KA-03-MY-4123',
        confidence,
        view,
        inferredCategory: 'SUV',
        inferredMakeModel: 'Demo Vehicle',
        manualOverrideRecommended: confidence < 0.8,
      };
    }

    try {
      const response = await fetch(this.apiUrl, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Token ${this.apiToken}`,
        },
        body: JSON.stringify({ upload: imageBase64 }),
      });

      if (!response.ok) {
        throw new AppError(502, 'PLATE_RECOGNIZER_ERROR', 'Failed to contact PlateRecognizer service.');
      }

      const data = (await response.json()) as any;
      const bestMatch = data.results?.[0];

      if (!bestMatch) {
        throw new AppError(422, 'PLATE_NOT_RECOGNIZED', 'No licence plate could be recognized in the image.');
      }

      const vehicle = bestMatch.vehicle || {};
      const rawType = String(vehicle.type || '').toLowerCase();
      const make = vehicle.make?.[0]?.make || '';
      const model = vehicle.model?.[0]?.model || '';
      let inferredCategory: VehicleCategory | undefined;
      if (rawType === 'suv') inferredCategory = 'SUV';
      else if (rawType === 'sedan') inferredCategory = 'Sedan';
      else if (rawType === 'hatchback') inferredCategory = 'Hatchback';
      else if (rawType === 'mpv' || rawType === 'van') inferredCategory = 'MPV';
      else if (rawType === 'motorcycle') inferredCategory = '2-Wheeler';

      const confidence = typeof bestMatch.score === 'number' ? bestMatch.score : 1;
      return {
        plate: String(bestMatch.plate).toUpperCase(),
        confidence,
        view,
        inferredCategory,
        inferredMakeModel: `${make} ${model}`.trim() || undefined,
        manualOverrideRecommended: confidence < 0.8,
      };
    } catch (err: any) {
      if (err instanceof AppError) throw err;
      throw new AppError(502, 'PLATE_RECOGNIZER_ERROR', `Plate recognition call failed: ${err.message}`);
    }
  }
}
export const plateRecognizerAdapterInstance = new PlateRecognizerAdapter();
