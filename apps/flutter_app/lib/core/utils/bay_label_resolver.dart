import '../../domain/entities/bootstrap.dart';

String resolveBayLabel(
  Bootstrap? bootstrap,
  String bayId, {
  String? centerId,
}) {
  if (bootstrap == null) {
    return bayId;
  }

  final centers = centerId == null
      ? bootstrap.centers
      : bootstrap.centers.where((center) => center.centerId == centerId);

  for (final center in centers) {
    for (final bay in center.bays) {
      if (bay.bayId == bayId) {
        return bay.label;
      }
    }
  }

  for (final center in bootstrap.centers) {
    for (final bay in center.bays) {
      if (bay.bayId == bayId) {
        return bay.label;
      }
    }
  }

  return bayId;
}
