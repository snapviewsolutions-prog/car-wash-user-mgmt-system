import 'package:dio/dio.dart';

import '../../../core/config/api_url_presets.dart';
import '../../../domain/entities/activation_result.dart';
import '../discovery_adapter.dart';

class RestDiscoveryAdapter implements DiscoveryAdapter {
  RestDiscoveryAdapter({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  @override
  Future<ActivationResult> activate({
    required String discoveryBaseUrl,
    required String enterpriseId,
    String? installCode,
  }) {
    return _postActivation(
      baseUrl: discoveryBaseUrl,
      path: '/discovery/activate',
      body: {
        'enterpriseId': enterpriseId.trim(),
        if (installCode != null && installCode.trim().isNotEmpty)
          'installCode': installCode.trim(),
      },
    );
  }

  @override
  Future<ActivationResult> resolveActivated({
    required String discoveryBaseUrl,
    required String enterpriseId,
  }) {
    return _postActivation(
      baseUrl: discoveryBaseUrl,
      path: '/discovery/resolve',
      body: {'enterpriseId': enterpriseId.trim()},
    );
  }

  @override
  Future<ActivationResult> verifyEnrollment({
    required String discoveryBaseUrl,
    required String token,
  }) {
    return _postActivation(
      baseUrl: discoveryBaseUrl,
      path: '/discovery/verify-enrollment',
      body: {'token': token},
    );
  }

  Future<ActivationResult> _postActivation({
    required String baseUrl,
    required String path,
    required Map<String, dynamic> body,
  }) async {
    final normalizedBase = normalizeApiBaseUrl(baseUrl);
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '$normalizedBase$path',
        data: body,
        options: Options(
          contentType: Headers.jsonContentType,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
          sendTimeout: const Duration(seconds: 15),
        ),
      );
      return ActivationResult.fromJson(response.data!);
    } on DioException catch (error) {
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        throw DiscoveryException(
          'Discovery service timed out reaching $normalizedBase$path. '
          'Check DISCOVERY_BASE_URL and network.',
          code: 'DISCOVERY_TIMEOUT',
          statusCode: error.response?.statusCode,
        );
      }
      final data = error.response?.data;
      var message = data is Map<String, dynamic>
          ? (data['error'] as String? ?? error.message ?? 'Discovery failed')
          : (error.message ?? 'Discovery failed');
      if (error.response?.statusCode == 404 &&
          path.startsWith('/discovery/')) {
        message =
            'Discovery endpoint not found at $normalizedBase$path. '
            'Use the Discovery API URL (not the tenant API URL).';
      }
      throw DiscoveryException(
        message,
        code: data is Map<String, dynamic> ? data['code'] as String? : null,
        statusCode: error.response?.statusCode,
      );
    }
  }
}
