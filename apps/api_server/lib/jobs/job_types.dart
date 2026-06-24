/// Wash service types snapshotted on each job for analytics.
class JobTypes {
  JobTypes._();

  static const fullWash = 'Full Wash';
  static const bodyWash = 'Body Wash';
  static const polishAndWax = 'Polish & Wax';
  static const interiorDeepClean = 'Interior Deep Clean';

  static const values = {fullWash, bodyWash, polishAndWax, interiorDeepClean};

  static bool isValid(String? value) =>
      value != null && values.contains(value);
}
