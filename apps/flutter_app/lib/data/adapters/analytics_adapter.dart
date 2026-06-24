import '../../domain/entities/analytics.dart';

abstract class AnalyticsAdapter {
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
