import 'subscription.dart';
import 'analytics.dart';

class Bay {
  const Bay({
    required this.bayId,
    required this.label,
    required this.isActive,
  });

  final String bayId;
  final String label;
  final bool isActive;

  factory Bay.fromJson(Map<String, dynamic> json) {
    return Bay(
      bayId: json['bayId'] as String,
      label: json['label'] as String,
      isActive: json['isActive'] as bool? ?? true,
    );
  }
}

class WashCenter {
  const WashCenter({
    required this.centerId,
    required this.name,
    required this.bays,
  });

  final String centerId;
  final String name;
  final List<Bay> bays;

  factory WashCenter.fromJson(Map<String, dynamic> json) {
    final baysJson = json['bays'] as List<dynamic>? ?? [];
    return WashCenter(
      centerId: json['centerId'] as String,
      name: json['name'] as String,
      bays: baysJson.map((bay) => Bay.fromJson(bay as Map<String, dynamic>)).toList(),
    );
  }
}

class Bootstrap {
  const Bootstrap({
    required this.enterpriseId,
    required this.name,
    required this.featureFlags,
    required this.centers,
    this.subscription,
    this.analyticsSettings = const AnalyticsSettings(
      supervisorAnalyticsEnabled: true,
      supervisorFinancialAccessEnabled: false,
    ),
  });

  final String enterpriseId;
  final String name;
  final Map<String, bool> featureFlags;
  final List<WashCenter> centers;
  final Subscription? subscription;
  final AnalyticsSettings analyticsSettings;

  factory Bootstrap.fromJson(Map<String, dynamic> json) {
    final flags = (json['featureFlags'] as Map<String, dynamic>? ?? {})
        .map((key, value) => MapEntry(key, value as bool));
    final centersJson = json['centers'] as List<dynamic>? ?? [];
    return Bootstrap(
      enterpriseId: json['enterpriseId'] as String,
      name: json['name'] as String,
      featureFlags: flags,
      centers: centersJson
          .map((center) => WashCenter.fromJson(center as Map<String, dynamic>))
          .toList(),
      subscription: Subscription.fromJson(
        json['subscription'] as Map<String, dynamic>?,
      ),
      analyticsSettings: AnalyticsSettings.fromJson(
        json['analyticsSettings'] as Map<String, dynamic>?,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'enterpriseId': enterpriseId,
    'name': name,
    'featureFlags': featureFlags,
    'centers': centers
        .map(
          (center) => {
            'centerId': center.centerId,
            'name': center.name,
            'bays': center.bays
                .map(
                  (bay) => {
                    'bayId': bay.bayId,
                    'label': bay.label,
                    'isActive': bay.isActive,
                  },
                )
                .toList(),
          },
        )
        .toList(),
    if (subscription != null) 'subscription': subscription!.toJson(),
    'analyticsSettings': analyticsSettings.toJson(),
  };
}
