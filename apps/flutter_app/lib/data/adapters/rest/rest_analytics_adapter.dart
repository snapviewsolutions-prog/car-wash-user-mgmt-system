import 'package:dio/dio.dart';

import '../../../domain/entities/analytics.dart';
import '../analytics_adapter.dart';
import 'dio_client.dart';

class RestAnalyticsAdapter implements AnalyticsAdapter {
  RestAnalyticsAdapter(this._client);

  final DioClient _client;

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
