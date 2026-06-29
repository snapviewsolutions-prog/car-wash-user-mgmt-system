import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../../../core/config/app_config.dart';
import '../../../core/utils/pii_redactor.dart';

typedef TokenRefreshCallback = Future<bool> Function();

class DioClient {
  DioClient({String? accessToken, Dio? dio}) {
    _dio = dio ??
        Dio(
          BaseOptions(
            baseUrl: AppConfig.apiBaseUrl,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 30),
            headers: {'Content-Type': 'application/json'},
          ),
        );
    _accessToken = accessToken;
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = _accessToken;
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          if (error.response?.statusCode == 401 &&
              _tokenRefresh != null &&
              error.requestOptions.extra['retried'] != true) {
            final refreshed = await _tokenRefresh!();
            if (refreshed) {
              final opts = error.requestOptions;
              opts.extra['retried'] = true;
              opts.headers['Authorization'] = 'Bearer $_accessToken';
              try {
                final response = await _dio.fetch(opts);
                handler.resolve(response);
                return;
              } catch (e) {
                // fall through
              }
            }
          }
          handler.next(error);
        },
      ),
    );
    if (kDebugMode) {
      _dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final data = options.data;
            if (data is Map<String, dynamic>) {
              debugPrint('[HTTP] ${options.method} ${options.uri}');
              debugPrint('[HTTP] body ${PiiRedactor.redactMap(data)}');
            }
            handler.next(options);
          },
          onResponse: (response, handler) {
            final data = response.data;
            if (data is Map<String, dynamic>) {
              debugPrint('[HTTP] ${response.statusCode} ${response.requestOptions.uri}');
              debugPrint('[HTTP] response ${PiiRedactor.redactMap(data)}');
            }
            handler.next(response);
          },
          onError: (error, handler) {
            final data = error.response?.data;
            if (data is Map<String, dynamic>) {
              debugPrint('[HTTP] error ${PiiRedactor.redactMap(data)}');
            }
            handler.next(error);
          },
        ),
      );
    }
  }

  late final Dio _dio;
  String? _accessToken;
  TokenRefreshCallback? _tokenRefresh;

  Dio get dio => _dio;

  void setAccessToken(String? token) {
    _accessToken = token;
  }

  void setBaseUrl(String baseUrl) {
    _dio.options.baseUrl = baseUrl;
  }

  void setTokenRefreshHandler(TokenRefreshCallback? handler) {
    _tokenRefresh = handler;
  }

  /// DELETE endpoints return 204 with an empty body. Dio's default JSON decoder
  /// fails on that combination when Content-Type is application/json.
  Future<void> deleteNoContent(String path) async {
    await _dio.delete<void>(
      path,
      options: Options(
        responseType: ResponseType.plain,
        validateStatus: (status) => status != null && status >= 200 && status < 300,
      ),
    );
  }
}

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

String messageFromDio(DioException error) {
  final response = error.response;
  if (response?.data is Map<String, dynamic>) {
    final body = response!.data as Map<String, dynamic>;
    final errorMessage = body['error'];
    if (errorMessage is String && errorMessage.isNotEmpty) {
      final resetsAt = body['resetsAt'];
      if (resetsAt is String && resetsAt.isNotEmpty) {
        final resetTime = DateTime.tryParse(resetsAt)?.toLocal();
        if (resetTime != null) {
          final formatted = DateFormat('MMM d, h:mm a').format(resetTime);
          return '$errorMessage Try again after $formatted.';
        }
      }
      return errorMessage;
    }
    final message = body['message'];
    if (message is String && message.isNotEmpty) {
      return message;
    }
  }
  final statusCode = response?.statusCode;
  if (statusCode == 429) {
    return 'Daily sync limit reached. Showing cached data when available.';
  }
  if (statusCode != null && statusCode >= 500) {
    return 'Server error ($statusCode). Try again shortly.';
  }
  return error.message ?? 'Request failed';
}
