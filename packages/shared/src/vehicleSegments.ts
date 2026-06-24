/** Six-segment top-view schematic: four sides + front + rear. */
export const VEHICLE_SEGMENT_IDS = [
  'front',
  'rear',
  'left_side',
  'right_side',
  'left_quarter',
  'right_quarter',
] as const;

export type VehicleSegmentId = (typeof VEHICLE_SEGMENT_IDS)[number];

export const VEHICLE_SEGMENT_LABELS: Record<VehicleSegmentId, string> = {
  front: 'Front',
  rear: 'Rear',
  left_side: 'Left Side',
  right_side: 'Right Side',
  left_quarter: 'Left Quarter',
  right_quarter: 'Right Quarter',
};

export function normalizePlateKey(plate: string): string {
  return plate.toUpperCase().replace(/[^A-Z0-9]/g, '');
}
