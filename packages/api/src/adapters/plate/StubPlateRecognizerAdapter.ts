import type { VehicleCategory } from '@carwash/shared';
import { AppError } from '../../shared/errors';
import type { PlateRecognitionResult, PlateView } from './PlateRecognizerAdapter';

/**
 * Placeholder plate recognition — no Plate Recognizer API calls.
 * Enable tenant analyzePlateEnabled and wire a real provider later.
 */
export class StubPlateRecognizerAdapter {
  async recognizePlate(_imageBase64: string, _view?: PlateView): Promise<PlateRecognitionResult> {
    throw new AppError(
      501,
      'PLATE_ANALYSIS_NOT_CONFIGURED',
      'Plate analysis is not configured. Enter the plate manually.',
    );
  }

  /** Demo/mock scan for integration tests and optional dev tooling. */
  async recognizePlateDemo(view?: PlateView): Promise<PlateRecognitionResult> {
    const confidence = view === 'back' ? 0.71 : 0.92;
    return {
      plate: view === 'back' ? 'KA-03-MY-9999' : 'KA-03-MY-4123',
      confidence,
      view,
      inferredCategory: 'SUV' as VehicleCategory,
      inferredMakeModel: 'Demo Vehicle',
      manualOverrideRecommended: true,
    };
  }
}

export const stubPlateRecognizerAdapterInstance = new StubPlateRecognizerAdapter();
