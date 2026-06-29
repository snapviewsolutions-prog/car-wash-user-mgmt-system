class AnalyticsQueryRequest {
  AnalyticsQueryRequest({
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

  factory AnalyticsQueryRequest.fromJson(Map<String, dynamic> json) {
    return AnalyticsQueryRequest(
      dateFrom: DateTime.parse(json['dateFrom'] as String).toUtc(),
      dateTo: DateTime.parse(json['dateTo'] as String).toUtc(),
      centerIds: _stringList(json['centerIds']),
      bayIds: _stringList(json['bayIds']),
      vehicleTypes: _stringList(json['vehicleTypes']),
      jobTypes: _stringList(json['jobTypes']),
      compareWith: json['compareWith'] as String?,
    );
  }

  void validate() {
    if (!dateTo.isAfter(dateFrom)) {
      throw AnalyticsQueryValidationException('dateTo must be after dateFrom');
    }
    final maxRange = const Duration(days: 730);
    if (dateTo.difference(dateFrom) > maxRange) {
      throw AnalyticsQueryValidationException('Date range cannot exceed 2 years');
    }
    if (compareWith != null &&
        compareWith != 'previous_period' &&
        compareWith != 'year_ago') {
      throw AnalyticsQueryValidationException(
        'compareWith must be previous_period, year_ago, or omitted',
      );
    }
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) {
      return const [];
    }
    return value.map((item) => item.toString()).toList();
  }
}

class AnalyticsQueryValidationException implements Exception {
  AnalyticsQueryValidationException(this.message);

  final String message;
}

class DailySummaryRequest {
  DailySummaryRequest({
    required this.date,
    this.centerId,
    this.forceRefresh = false,
  });

  final DateTime date;
  final String? centerId;
  final bool forceRefresh;

  factory DailySummaryRequest.fromJson(Map<String, dynamic> json) {
    return DailySummaryRequest(
      date: DateTime.parse(json['date'] as String).toUtc(),
      centerId: json['centerId'] as String?,
      forceRefresh: json['forceRefresh'] as bool? ?? false,
    );
  }

  void validate() {
    // Calendar day only — time component is ignored.
  }

  DateTime get dayStart =>
      DateTime.utc(date.year, date.month, date.day);

  DateTime get dayEnd => dayStart.add(const Duration(days: 1));

  bool get isToday {
    final now = DateTime.now().toUtc();
    return dayStart.year == now.year &&
        dayStart.month == now.month &&
        dayStart.day == now.day;
  }
}

class AnalyticsComparisonWindow {
  const AnalyticsComparisonWindow({
    required this.dateFrom,
    required this.dateTo,
    required this.label,
  });

  final DateTime dateFrom;
  final DateTime dateTo;
  final String label;
}

AnalyticsComparisonWindow? resolveComparisonWindow(
  AnalyticsQueryRequest request,
) {
  if (request.compareWith == null) {
    return null;
  }
  final duration = request.dateTo.difference(request.dateFrom);
  if (request.compareWith == 'previous_period') {
    return AnalyticsComparisonWindow(
      dateFrom: request.dateFrom.subtract(duration),
      dateTo: request.dateFrom,
      label: 'previous_period',
    );
  }
  return AnalyticsComparisonWindow(
    dateFrom: DateTime.utc(
      request.dateFrom.year - 1,
      request.dateFrom.month,
      request.dateFrom.day,
    ),
    dateTo: DateTime.utc(
      request.dateTo.year - 1,
      request.dateTo.month,
      request.dateTo.day,
    ),
    label: 'year_ago',
  );
}
