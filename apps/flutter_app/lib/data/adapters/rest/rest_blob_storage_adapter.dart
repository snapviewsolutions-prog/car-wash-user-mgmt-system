import 'dart:convert';

import 'package:dio/dio.dart';

import '../blob_storage_adapter.dart';
import 'dio_client.dart';

class RestBlobStorageAdapter implements BlobStorageAdapter {
  RestBlobStorageAdapter(this._client);

  final DioClient _client;

  @override
  Future<Map<String, dynamic>> uploadJobImage({
    required String jobId,
    required List<int> content,
    required String segment,
    String? contentType,
  }) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/jobs/$jobId/images',
        data: {
          'contentBase64': base64Encode(content),
          'segment': segment,
          'contentType': ?contentType,
        },
      );
      return response.data ?? {};
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }
}
