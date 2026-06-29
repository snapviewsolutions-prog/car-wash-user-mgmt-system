import 'package:dio/dio.dart';

import '../../../core/utils/api_cache_service.dart';
import '../../../domain/entities/analytics.dart';
import '../analytics_adapter.dart';
import 'dio_client.dart';

class RestAnalyticsAdapter implements AnalyticsAdapter {
  RestAnalyticsAdapter(this._client);

  final DioClient _client;

  @override
  Future<AnalyticsStatus> getStatus() async {
    final cacheKey = ApiCacheService.instance.keyFor('analytics-status', const {});
    final cached = await ApiCacheService.instance.get<AnalyticsStatus>(
      cacheKey,
      (json) => AnalyticsStatus.fromJson(json),
    );
    // Keep polling until Athena export lands — do not cache a not-ready status.
    if (cached != null && cached.ready) return cached;
    try {
      final response = await _client.dio.get<Map<String, dynamic>>('/analytics/status');
      final status = AnalyticsStatus.fromJson(response.data!);
      if (status.ready) {
        await ApiCacheService.instance.put(cacheKey, response.data!);
      } else {
        await ApiCacheService.instance.remove(cacheKey);
      }
      return status;
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<AnalyticsDashboard> query(AnalyticsQueryRequest request) async {
    final payload = request.toJson();
    final cacheKey = ApiCacheService.instance.keyFor('analytics-query', payload);
    final cached = await ApiCacheService.instance.get<AnalyticsDashboard>(
      cacheKey,
      (json) => AnalyticsDashboard.fromJson(json),
    );
    if (cached != null) return cached;
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/analytics/query',
        data: payload,
      );
      final dashboard = AnalyticsDashboard.fromJson(response.data!);
      await ApiCacheService.instance.put(cacheKey, response.data!);
      return dashboard;
    } on DioException catch (error) {
      if (error.response?.statusCode == 429) {
        final stale = await ApiCacheService.instance.get<AnalyticsDashboard>(
          cacheKey,
          (json) => AnalyticsDashboard.fromJson(json),
        );
        if (stale != null) return stale;
      }
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<DailySummary> dailySummary(DailySummaryRequest request) async {
    final payload = request.toJson();
    final skipCache = request.forceRefresh || request.isToday;
    final cacheKey = ApiCacheService.instance.keyFor('analytics-daily-summary', payload);

    if (!skipCache) {
      final cached = await ApiCacheService.instance.get<DailySummary>(
        cacheKey,
        (json) => DailySummary.fromJson(json),
      );
      if (cached != null) return cached;
    } else if (request.forceRefresh) {
      await ApiCacheService.instance.remove(cacheKey);
    }

    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/analytics/daily-summary',
        data: payload,
      );
      final summary = DailySummary.fromJson(response.data!);
      if (!skipCache) {
        await ApiCacheService.instance.put(cacheKey, response.data!);
      }
      return summary;
    } on DioException catch (error) {
      if (error.response?.statusCode == 429 && !skipCache) {
        final stale = await ApiCacheService.instance.get<DailySummary>(
          cacheKey,
          (json) => DailySummary.fromJson(json),
        );
        if (stale != null) return stale;
      }
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<AnalyticsSettings> updateAnalyticsSettings(AnalyticsSettings settings) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/enterprise/analytics-settings',
        data: settings.toJson(),
      );
      return AnalyticsSettings.fromJson(response.data);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<AnalyticsSummary> getSummary({
    required String period,
    String? centerId,
  }) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        '/analytics/summary',
        queryParameters: {
          'period': period,
          'centerId': ?centerId,
        },
      );
      return AnalyticsSummary.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<BayUtilization> getBayUtilization({
    required String period,
    String? centerId,
  }) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        '/analytics/bay-utilization',
        queryParameters: {
          'period': period,
          'centerId': ?centerId,
        },
      );
      return BayUtilization.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<UserPerformance> getUserPerformance({
    required String period,
    String? centerId,
  }) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        '/analytics/user-performance',
        queryParameters: {
          'period': period,
          'centerId': ?centerId,
        },
      );
      return UserPerformance.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }
}
