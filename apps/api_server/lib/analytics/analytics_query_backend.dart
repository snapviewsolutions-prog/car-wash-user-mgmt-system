import 'analytics_query_models.dart';

/// Executes analytics aggregations (Athena in production, Postgres in tests).
abstract class AnalyticsQueryBackend {
  bool get isConfigured;

  Future<Map<String, dynamic>> query({
    required String enterpriseId,
    required AnalyticsQueryRequest request,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
    required bool includeFinancial,
    required bool includeOperations,
    required int activeBayCount,
    required Map<String, String> centerNames,
    required Map<String, String> bayLabels,
    required bool singleCenterScope,
  });

  Future<Map<String, dynamic>> dailySummary({
    required String enterpriseId,
    required DateTime dayStart,
    required DateTime dayEnd,
    required List<String> centerIds,
    required bool includeFinancial,
    required bool includeOperations,
    required Map<String, String> centerNames,
  });
}

class UnconfiguredAnalyticsQueryBackend implements AnalyticsQueryBackend {
  @override
  bool get isConfigured => false;

  @override
  Future<Map<String, dynamic>> query({
    required String enterpriseId,
    required AnalyticsQueryRequest request,
    required List<String> centerIds,
    required List<String> bayIds,
    required List<String> vehicleTypes,
    required List<String> jobTypes,
    required bool includeFinancial,
    required bool includeOperations,
    required int activeBayCount,
    required Map<String, String> centerNames,
    required Map<String, String> bayLabels,
    required bool singleCenterScope,
  }) {
    throw AnalyticsBackendNotConfiguredException();
  }

  @override
  Future<Map<String, dynamic>> dailySummary({
    required String enterpriseId,
    required DateTime dayStart,
    required DateTime dayEnd,
    required List<String> centerIds,
    required bool includeFinancial,
    required bool includeOperations,
    required Map<String, String> centerNames,
  }) {
    throw AnalyticsBackendNotConfiguredException();
  }
}

class AnalyticsBackendNotConfiguredException implements Exception {
  @override
  String toString() => 'Analytics query backend is not configured (Athena required)';
}
