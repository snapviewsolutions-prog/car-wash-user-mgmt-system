/// Vehicle body types for new job entry.
class VehicleTypes {
  VehicleTypes._();

  static const hatchback = 'Hatchback';
  static const bike = 'Bike';
  static const sedan = 'Sedan';
  static const suv = 'SUV';
  static const miniSuv = 'Mini-SUV';
  static const others = 'Others';

  static const dropdownOptions = [
    hatchback,
    bike,
    sedan,
    suv,
    miniSuv,
    others,
  ];

  static const predefined = {
    hatchback,
    bike,
    sedan,
    suv,
    miniSuv,
  };

  static bool isPredefined(String? value) =>
      value != null && predefined.contains(value);

  /// Maps stored value back to dropdown selection.
  static String? selectionForStored(String? stored) {
    if (stored == null || stored.trim().isEmpty) {
      return null;
    }
    if (predefined.contains(stored)) {
      return stored;
    }
    return others;
  }

  static String? customTextForStored(String? stored) {
    if (stored == null || stored.trim().isEmpty) {
      return null;
    }
    if (predefined.contains(stored)) {
      return null;
    }
    return stored;
  }

  static String? resolveForStorage({
    required String? selected,
    String? customOther,
  }) {
    if (selected == null || selected.isEmpty) {
      return null;
    }
    if (selected == others) {
      final custom = customOther?.trim();
      if (custom == null || custom.isEmpty) {
        return null;
      }
      return custom;
    }
    return selected;
  }
}
