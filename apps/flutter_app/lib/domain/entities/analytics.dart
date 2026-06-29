class AnalyticsSettings {
  const AnalyticsSettings({
    required this.supervisorAnalyticsEnabled,
    required this.supervisorFinancialAccessEnabled,
  });

  final bool supervisorAnalyticsEnabled;
  final bool supervisorFinancialAccessEnabled;

  factory AnalyticsSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const AnalyticsSettings(
        supervisorAnalyticsEnabled: true,
        supervisorFinancialAccessEnabled: false,
      );
    }
    return AnalyticsSettings(
      supervisorAnalyticsEnabled: json['supervisorAnalyticsEnabled'] as bool? ?? true,
      supervisorFinancialAccessEnabled:
          json['supervisorFinancialAccessEnabled'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'supervisorAnalyticsEnabled': supervisorAnalyticsEnabled,
    'supervisorFinancialAccessEnabled': supervisorFinancialAccessEnabled,
  };
}

class AnalyticsStatus {
  const AnalyticsStatus({
    required this.ready,
    required this.summaryReady,
    required this.athenaEnabled,
    required this.capabilities,
    required this.analyticsSettings,
  });

  final bool ready;
  final bool summaryReady;
  final bool athenaEnabled;
  final AnalyticsCapabilities capabilities;
  final AnalyticsSettings analyticsSettings;

  factory AnalyticsStatus.fromJson(Map<String, dynamic> json) {
    final capabilities = AnalyticsCapabilities.fromJson(
      json['capabilities'] as Map<String, dynamic>? ?? {},
    );
    final summaryReady = json['summaryReady'] as bool? ??
        capabilities.summary;
    return AnalyticsStatus(
      ready: json['ready'] as bool? ?? false,
      summaryReady: summaryReady,
      athenaEnabled: json['athenaEnabled'] as bool? ?? false,
      capabilities: capabilities,
      analyticsSettings: AnalyticsSettings.fromJson(
        json['analyticsSettings'] as Map<String, dynamic>?,
      ),
    );
  }
}

class AnalyticsCapabilities {
  const AnalyticsCapabilities({
    required this.summary,
    required this.operations,
    required this.financial,
  });

  final bool summary;
  final bool operations;
  final bool financial;

  factory AnalyticsCapabilities.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] as bool? ?? true;
    return AnalyticsCapabilities(
      summary: summary,
      operations: json['operations'] as bool? ?? false,
      financial: json['financial'] as bool? ?? false,
    );
  }
}

class AnalyticsQueryRequest {
  const AnalyticsQueryRequest({
    required this.dateFrom,
    required this.dateTo,
    this.centerIds = const [],
    this.bayIds = const [],
    this.vehicleTypes = const [],
    this.jobTypes = const [],
    this.compareWith,
  });

  final DateTime dateFrom;
  final DateTime dateTo;
  final List<String> centerIds;
  final List<String> bayIds;
  final List<String> vehicleTypes;
  final List<String> jobTypes;
  final String? compareWith;

  Map<String, dynamic> toJson() => {
    'dateFrom': dateFrom.toUtc().toIso8601String(),
    'dateTo': dateTo.toUtc().toIso8601String(),
    if (centerIds.isNotEmpty) 'centerIds': centerIds,
    if (bayIds.isNotEmpty) 'bayIds': bayIds,
    if (vehicleTypes.isNotEmpty) 'vehicleTypes': vehicleTypes,
    if (jobTypes.isNotEmpty) 'jobTypes': jobTypes,
    if (compareWith != null) 'compareWith': compareWith,
  };
}

class DailySummaryRequest {
  const DailySummaryRequest({
    required this.date,
    this.centerId,
    this.forceRefresh = false,
  });

  final DateTime date;
  final String? centerId;
  final bool forceRefresh;

  bool get isToday {
    final now = DateTime.now();
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  Map<String, dynamic> toJson() => {
    'date': DateTime.utc(date.year, date.month, date.day).toIso8601String(),
    if (centerId != null) 'centerId': centerId,
    if (forceRefresh) 'forceRefresh': true,
  };
}

class DailySummary {
  const DailySummary({
    required this.date,
    required this.includeFinancial,
    required this.includeOperations,
    required this.outlets,
    this.asOf,
    this.dataSource,
  });

  final String date;
  final bool includeFinancial;
  final bool includeOperations;
  final List<DailySummaryOutlet> outlets;
  final DateTime? asOf;
  final String? dataSource;

  bool get isLive => dataSource == 'live';

  factory DailySummary.fromJson(Map<String, dynamic> json) {
    return DailySummary(
      date: json['date'] as String,
      includeFinancial: json['includeFinancial'] as bool? ?? false,
      includeOperations: json['includeOperations'] as bool? ?? true,
      outlets: (json['outlets'] as List<dynamic>? ?? [])
          .map((e) => DailySummaryOutlet.fromJson(e as Map<String, dynamic>))
          .toList(),
      asOf: json['asOf'] == null
          ? null
          : _parseUtcDateTime(json['asOf']).toLocal(),
      dataSource: json['dataSource'] as String?,
    );
  }
}

class DailySummaryOutlet {
  const DailySummaryOutlet({
    required this.centerId,
    required this.name,
    this.totalCollected,
    this.cashCollected,
    this.upiCollected,
    this.vehicleCount,
    this.vehiclesByJobType = const [],
  });

  final String centerId;
  final String name;
  final num? totalCollected;
  final num? cashCollected;
  final num? upiCollected;
  final int? vehicleCount;
  final List<JobTypeVehicleCount> vehiclesByJobType;

  factory DailySummaryOutlet.fromJson(Map<String, dynamic> json) {
    return DailySummaryOutlet(
      centerId: json['centerId'] as String,
      name: json['name'] as String? ?? json['centerId'] as String? ?? 'Outlet',
      totalCollected: json['totalCollected'] as num?,
      cashCollected: json['cashCollected'] as num?,
      upiCollected: json['upiCollected'] as num?,
      vehicleCount: _intOrNull(json['vehicleCount']),
      vehiclesByJobType: (json['vehiclesByJobType'] as List<dynamic>? ?? [])
          .map((e) => JobTypeVehicleCount.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class JobTypeVehicleCount {
  const JobTypeVehicleCount({
    required this.jobType,
    required this.vehicleCount,
  });

  final String jobType;
  final int vehicleCount;

  factory JobTypeVehicleCount.fromJson(Map<String, dynamic> json) {
    return JobTypeVehicleCount(
      jobType: json['jobType'] as String? ?? 'Unknown',
      vehicleCount: _intOrNull(json['vehicleCount']) ?? 0,
    );
  }
}

class AnalyticsDashboard {
  const AnalyticsDashboard({
    required this.cards,
    required this.revenueByVehicleType,
    required this.utilizationSlices,
    required this.revenueByJobType,
    required this.outletTable,
    required this.revenueTrend,
    required this.peakHourDistribution,
    required this.weekdayDistribution,
    required this.includeFinancial,
    required this.includeOperations,
    required this.singleCenterScope,
  });

  final List<AnalyticsCard> cards;
  final List<AnalyticsSlice> revenueByVehicleType;
  final List<AnalyticsSlice> utilizationSlices;
  final List<AnalyticsSlice> revenueByJobType;
  final List<OutletRow> outletTable;
  final List<RevenueTrendPoint> revenueTrend;
  final List<HourlyCount> peakHourDistribution;
  final List<WeekdayCount> weekdayDistribution;
  final bool includeFinancial;
  final bool includeOperations;
  final bool singleCenterScope;

  factory AnalyticsDashboard.fromJson(Map<String, dynamic> json) {
    final pies = json['pieCharts'] as Map<String, dynamic>? ?? {};
    return AnalyticsDashboard(
      cards: (json['cards'] as List<dynamic>? ?? [])
          .map((e) => AnalyticsCard.fromJson(e as Map<String, dynamic>))
          .toList(),
      revenueByVehicleType: _slices(pies['revenueByVehicleType']),
      utilizationSlices: _slices(pies['utilizationSlices']),
      revenueByJobType: _slices(pies['revenueByJobType']),
      outletTable: (json['outletTable'] as List<dynamic>? ?? [])
          .map((e) => OutletRow.fromJson(e as Map<String, dynamic>))
          .toList(),
      revenueTrend: (json['revenueTrend'] as List<dynamic>? ?? [])
          .map((e) => RevenueTrendPoint.fromJson(e as Map<String, dynamic>))
          .toList(),
      peakHourDistribution: (json['peakHourDistribution'] as List<dynamic>? ?? [])
          .map((e) => HourlyCount.fromJson(e as Map<String, dynamic>))
          .toList(),
      weekdayDistribution: (json['weekdayDistribution'] as List<dynamic>? ?? [])
          .map((e) => WeekdayCount.fromJson(e as Map<String, dynamic>))
          .toList(),
      includeFinancial: json['includeFinancial'] as bool? ?? false,
      includeOperations: json['includeOperations'] as bool? ?? false,
      singleCenterScope: json['singleCenterScope'] as bool? ?? false,
    );
  }

  static List<AnalyticsSlice> _slices(dynamic value) {
    return (value as List<dynamic>? ?? [])
        .map((e) => AnalyticsSlice.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  AnalyticsCard get currentCard {
    for (final card in cards) {
      if (card.label == 'current') {
        return card;
      }
    }
    return cards.isNotEmpty
        ? cards.first
        : const AnalyticsCard(label: 'current');
  }

  AnalyticsCard? get comparisonCard {
    for (final card in cards) {
      if (card.label == 'comparison') {
        return card;
      }
    }
    return null;
  }
}

class AnalyticsCard {
  const AnalyticsCard({
    required this.label,
    this.washCount,
    this.revenue,
    this.bayUtilization,
    this.avgQueueWaitMinutes,
    this.repeatPatronRate,
    this.avgRevenuePerWash,
    this.revenueDelta,
    this.washCountDelta,
    this.bayUtilizationDelta,
    this.avgQueueWaitMinutesDelta,
    this.repeatPatronRateDelta,
  });

  final String label;
  final int? washCount;
  final num? revenue;
  final num? bayUtilization;
  final num? avgQueueWaitMinutes;
  final num? repeatPatronRate;
  final num? avgRevenuePerWash;
  final num? revenueDelta;
  final num? washCountDelta;
  final num? bayUtilizationDelta;
  final num? avgQueueWaitMinutesDelta;
  final num? repeatPatronRateDelta;

  factory AnalyticsCard.fromJson(Map<String, dynamic> json) {
    return AnalyticsCard(
      label: json['label'] as String? ?? 'current',
      washCount: _intOrNull(json['washCount']),
      revenue: json['revenue'] as num?,
      bayUtilization: json['bayUtilization'] as num?,
      avgQueueWaitMinutes: json['avgQueueWaitMinutes'] as num?,
      repeatPatronRate: json['repeatPatronRate'] as num?,
      avgRevenuePerWash: json['avgRevenuePerWash'] as num?,
      revenueDelta: json['revenueDelta'] as num?,
      washCountDelta: json['washCountDelta'] as num?,
      bayUtilizationDelta: json['bayUtilizationDelta'] as num?,
      avgQueueWaitMinutesDelta: json['avgQueueWaitMinutesDelta'] as num?,
      repeatPatronRateDelta: json['repeatPatronRateDelta'] as num?,
    );
  }
}

class AnalyticsSlice {
  const AnalyticsSlice({
    required this.label,
    this.id,
    this.revenue,
    this.utilization,
    required this.percentage,
  });

  final String label;
  final String? id;
  final num? revenue;
  final num? utilization;
  final num percentage;

  factory AnalyticsSlice.fromJson(Map<String, dynamic> json) {
    return AnalyticsSlice(
      label: json['label'] as String? ?? json['id'] as String? ?? 'Unknown',
      id: json['id'] as String?,
      revenue: json['revenue'] as num?,
      utilization: json['utilization'] as num?,
      percentage: json['percentage'] as num? ?? 0,
    );
  }
}

class OutletRow {
  const OutletRow({
    required this.centerId,
    required this.name,
    required this.revenue,
    required this.washCount,
    this.bayUtilization,
  });

  final String centerId;
  final String name;
  final num revenue;
  final int washCount;
  final num? bayUtilization;

  factory OutletRow.fromJson(Map<String, dynamic> json) {
    return OutletRow(
      centerId: json['centerId'] as String,
      name: json['name'] as String,
      revenue: json['revenue'] as num? ?? 0,
      washCount: _intOrNull(json['washCount']) ?? 0,
      bayUtilization: json['bayUtilization'] as num?,
    );
  }
}

class RevenueTrendPoint {
  const RevenueTrendPoint({
    required this.weekStart,
    required this.revenue,
    required this.washCount,
    required this.showMonthLabel,
  });

  final DateTime weekStart;
  final num revenue;
  final int washCount;
  final bool showMonthLabel;

  factory RevenueTrendPoint.fromJson(Map<String, dynamic> json) {
    return RevenueTrendPoint(
      weekStart: _parseUtcDateTime(json['weekStart']),
      revenue: json['revenue'] as num? ?? 0,
      washCount: _intOrNull(json['washCount']) ?? 0,
      showMonthLabel: json['showMonthLabel'] as bool? ?? false,
    );
  }
}

class HourlyCount {
  const HourlyCount({required this.hour, required this.washCount});

  final int hour;
  final int washCount;

  factory HourlyCount.fromJson(Map<String, dynamic> json) {
    return HourlyCount(
      hour: _intOrNull(json['hour']) ?? 0,
      washCount: _intOrNull(json['washCount']) ?? 0,
    );
  }
}

class WeekdayCount {
  const WeekdayCount({
    required this.weekday,
    required this.weekdayIndex,
    required this.washCount,
  });

  final String weekday;
  final int weekdayIndex;
  final int washCount;

  factory WeekdayCount.fromJson(Map<String, dynamic> json) {
    return WeekdayCount(
      weekday: json['weekday'] as String,
      weekdayIndex: _intOrNull(json['weekdayIndex']) ?? 0,
      washCount: _intOrNull(json['washCount']) ?? 0,
    );
  }
}

int? _intOrNull(dynamic value) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value.toString());
}

DateTime _parseUtcDateTime(dynamic value) {
  if (value is DateTime) {
    return value.toUtc();
  }
  final text = value?.toString().trim() ?? '';
  if (text.isEmpty) {
    return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }
  final direct = DateTime.tryParse(text);
  if (direct != null) {
    return direct.toUtc();
  }
  // Athena returns "2024-01-01 00:00:00.000" (optional " UTC" suffix).
  final normalized = text.contains('T')
      ? text.replaceAll(RegExp(r' UTC$'), 'Z')
      : '${text.replaceAll(RegExp(r' UTC$'), '').replaceFirst(' ', 'T')}Z';
  return DateTime.parse(normalized).toUtc();
}

// Legacy models kept for adapter compatibility during migration.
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
      jobsCount: _intOrNull(json['jobsCount']) ?? 0,
      revenue: json['revenue'] as num? ?? 0,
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
      occupiedMinutes: _intOrNull(json['occupiedMinutes']) ?? 0,
      availableMinutes: _intOrNull(json['availableMinutes']) ?? 0,
      utilization: json['utilization'] as num? ?? 0,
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
      jobsCompleted: _intOrNull(json['jobsCompleted']) ?? 0,
      revenueHandled: json['revenueHandled'] as num? ?? 0,
    );
  }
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
