/// Vehicle body types used on vehicles and snapshotted on jobs.
class VehicleTypes {
  VehicleTypes._();

  static const hatchback = 'Hatchback';
  static const bike = 'Bike';
  static const sedan = 'Sedan';
  static const suv = 'SUV';
  static const miniSuv = 'Mini-SUV';
  static const others = 'Others';

  static const predefined = {
    hatchback,
    bike,
    sedan,
    suv,
    miniSuv,
  };

  static bool isValidStored(String? value) {
    if (value == null) {
      return true;
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return true;
    }
    if (trimmed == others) {
      return false;
    }
    return trimmed.length <= 64;
  }
}
