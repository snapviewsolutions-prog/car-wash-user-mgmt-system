import '../../domain/entities/analytics.dart';

abstract class AnalyticsAdapter {
  Future<AnalyticsStatus> getStatus();

  Future<AnalyticsDashboard> query(AnalyticsQueryRequest request);

  Future<DailySummary> dailySummary(DailySummaryRequest request);

  Future<AnalyticsSettings> updateAnalyticsSettings(AnalyticsSettings settings);

  Future<AnalyticsSummary> getSummary({
    required String period,
    String? centerId,
  });

  Future<BayUtilization> getBayUtilization({
    required String period,
    String? centerId,
  });

  Future<UserPerformance> getUserPerformance({
    required String period,
    String? centerId,
  });
}
