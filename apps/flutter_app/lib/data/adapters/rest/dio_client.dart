import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/utils/pii_redactor.dart';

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

  Dio get dio => _dio;

  void setAccessToken(String? token) {
    _accessToken = token;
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
    final errorMessage = (response!.data as Map<String, dynamic>)['error'];
    if (errorMessage is String && errorMessage.isNotEmpty) {
      return errorMessage;
    }
  }
  final statusCode = response?.statusCode;
  if (statusCode != null && statusCode >= 500) {
    return 'Server error ($statusCode). Restart the API server and ensure Postgres is running.';
  }
  return error.message ?? 'Request failed';
}
