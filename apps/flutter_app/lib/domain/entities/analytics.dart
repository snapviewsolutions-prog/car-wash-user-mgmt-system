class AnalyticsSummary {
  const AnalyticsSummary({
    required this.period,
    required this.jobsCount,
    required this.revenue,
    this.centerId,
    this.periodStart,
    this.periodEnd,
  });

  final String period;
  final int jobsCount;
  final num revenue;
  final String? centerId;
  final String? periodStart;
  final String? periodEnd;

  factory AnalyticsSummary.fromJson(Map<String, dynamic> json) {
    return AnalyticsSummary(
      period: json['period'] as String,
      jobsCount: _asInt(json['jobsCount']),
      revenue: json['revenue'] as num,
      centerId: json['centerId'] as String?,
      periodStart: json['periodStart'] as String?,
      periodEnd: json['periodEnd'] as String?,
    );
  }
}

class BayUtilizationEntry {
  const BayUtilizationEntry({
    required this.bayId,
    required this.label,
    required this.occupiedMinutes,
    required this.availableMinutes,
    required this.utilization,
  });

  final String bayId;
  final String label;
  final int occupiedMinutes;
  final int availableMinutes;
  final num utilization;

  factory BayUtilizationEntry.fromJson(Map<String, dynamic> json) {
    return BayUtilizationEntry(
      bayId: json['bayId'] as String,
      label: json['label'] as String,
      occupiedMinutes: _asInt(json['occupiedMinutes']),
      availableMinutes: _asInt(json['availableMinutes']),
      utilization: json['utilization'] as num,
    );
  }
}

class BayUtilization {
  const BayUtilization({
    required this.period,
    required this.bays,
    this.centerId,
  });

  final String period;
  final List<BayUtilizationEntry> bays;
  final String? centerId;

  factory BayUtilization.fromJson(Map<String, dynamic> json) {
    final baysJson = json['bays'] as List<dynamic>? ?? [];
    return BayUtilization(
      period: json['period'] as String,
      centerId: json['centerId'] as String?,
      bays: baysJson
          .map((bay) => BayUtilizationEntry.fromJson(bay as Map<String, dynamic>))
          .toList(),
    );
  }
}

class UserPerformanceEntry {
  const UserPerformanceEntry({
    required this.userId,
    required this.displayName,
    required this.jobsCompleted,
    required this.revenueHandled,
  });

  final String userId;
  final String displayName;
  final int jobsCompleted;
  final num revenueHandled;

  factory UserPerformanceEntry.fromJson(Map<String, dynamic> json) {
    return UserPerformanceEntry(
      userId: json['userId'] as String,
      displayName: json['displayName'] as String,
      jobsCompleted: _asInt(json['jobsCompleted']),
      revenueHandled: json['revenueHandled'] as num,
    );
  }
}

int _asInt(dynamic value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.parse(value.toString());
}

class UserPerformance {
  const UserPerformance({
    required this.period,
    required this.users,
    this.centerId,
  });

  final String period;
  final List<UserPerformanceEntry> users;
  final String? centerId;

  factory UserPerformance.fromJson(Map<String, dynamic> json) {
    final usersJson = json['users'] as List<dynamic>? ?? [];
    return UserPerformance(
      period: json['period'] as String,
      centerId: json['centerId'] as String?,
      users: usersJson
          .map((user) => UserPerformanceEntry.fromJson(user as Map<String, dynamic>))
          .toList(),
    );
  }
}
