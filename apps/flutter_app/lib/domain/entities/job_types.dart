/// Wash service types snapshotted on each job for analytics.
class JobTypes {
  JobTypes._();

  static const fullWash = 'Full Wash';
  static const bodyWash = 'Body Wash';
  static const polishAndWax = 'Polish & Wax';
  static const interiorDeepClean = 'Interior Deep Clean';

  static const all = [fullWash, bodyWash, polishAndWax, interiorDeepClean];
}
