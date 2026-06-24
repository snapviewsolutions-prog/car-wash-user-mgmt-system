import 'job_types.dart';

/// Vehicle condition flags mapped to recommended wash packages.
class CarCondition {
  const CarCondition({
    required this.id,
    required this.label,
    required this.description,
    required this.recommendedJobType,
    required this.upgradeLabel,
  });

  final String id;
  final String label;
  final String description;
  final String recommendedJobType;
  final String upgradeLabel;
}

abstract final class CarConditions {
  static const paintFading = CarCondition(
    id: 'paint_fading',
    label: 'Paint fading / oxidation',
    description: 'Sun damage and dull clear coat visible on panels.',
    recommendedJobType: JobTypes.polishAndWax,
    upgradeLabel: 'Upgrade to Polish & Wax',
  );

  static const dirtyInterior = CarCondition(
    id: 'dirty_interior',
    label: 'Dirty interior',
    description: 'Stains, dust, or odors inside the cabin.',
    recommendedJobType: JobTypes.interiorDeepClean,
    upgradeLabel: 'Upgrade to Interior Deep Clean',
  );

  static const heavyMud = CarCondition(
    id: 'heavy_mud',
    label: 'Heavy mud / road grime',
    description: 'Thick dirt on lower panels and wheel arches.',
    recommendedJobType: JobTypes.fullWash,
    upgradeLabel: 'Upgrade to Full Wash',
  );

  static const lightDust = CarCondition(
    id: 'light_dust',
    label: 'Light dust only',
    description: 'Surface dust with no bonded contaminants.',
    recommendedJobType: JobTypes.bodyWash,
    upgradeLabel: 'Body Wash is sufficient',
  );

  static const all = [paintFading, dirtyInterior, heavyMud, lightDust];

  static CarCondition? byId(String id) {
    for (final condition in all) {
      if (condition.id == id) {
        return condition;
      }
    }
    return null;
  }

  /// Returns unique job-type recommendations for the selected conditions.
  static List<CarCondition> recommendationsFor(Set<String> selectedIds) {
    final seen = <String>{};
    final results = <CarCondition>[];
    for (final id in selectedIds) {
      final condition = byId(id);
      if (condition == null || seen.contains(condition.recommendedJobType)) {
        continue;
      }
      seen.add(condition.recommendedJobType);
      results.add(condition);
    }
    return results;
  }
}
