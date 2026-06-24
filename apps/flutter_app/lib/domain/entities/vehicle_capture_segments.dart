/// Exterior zones on a top-down vehicle schematic (numbered 1–8).
enum VehicleExteriorSegment {
  front,
  rear,
  leftFront,
  leftRear,
  rightFront,
  rightRear,
  bonnet,
  top,
}

/// Optional interior damage photos (max 2 per job session).
enum VehicleInteriorSlot {
  interior1,
  interior2,
}

extension VehicleExteriorSegmentX on VehicleExteriorSegment {
  int get number => index + 1;

  String get label => switch (this) {
        VehicleExteriorSegment.front => 'Front',
        VehicleExteriorSegment.rear => 'Rear',
        VehicleExteriorSegment.leftFront => 'Left Front',
        VehicleExteriorSegment.leftRear => 'Left Rear',
        VehicleExteriorSegment.rightFront => 'Right Front',
        VehicleExteriorSegment.rightRear => 'Right Rear',
        VehicleExteriorSegment.bonnet => 'Bonnet',
        VehicleExteriorSegment.top => 'Top',
      };

  String get uploadKey => switch (this) {
        VehicleExteriorSegment.front => 'front',
        VehicleExteriorSegment.rear => 'rear',
        VehicleExteriorSegment.leftFront => 'left_front',
        VehicleExteriorSegment.leftRear => 'left_rear',
        VehicleExteriorSegment.rightFront => 'right_front',
        VehicleExteriorSegment.rightRear => 'right_rear',
        VehicleExteriorSegment.bonnet => 'bonnet',
        VehicleExteriorSegment.top => 'top',
      };
}

extension VehicleInteriorSlotX on VehicleInteriorSlot {
  int get number => index + 1;

  String get label => 'Interior $number';

  String get uploadKey => 'interior_$number';

  String get hint => 'Optional — mark bad interior condition';
}

const vehicleExteriorSegments = VehicleExteriorSegment.values;
const vehicleInteriorSlots = VehicleInteriorSlot.values;
const maxInteriorPhotos = 2;
