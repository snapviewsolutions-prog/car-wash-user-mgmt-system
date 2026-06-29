import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/theme/theme_state.dart';
import '../../../core/utils/local_image_storage.dart';
import '../blob_storage_adapter.dart';
import 'dio_client.dart';

typedef ImageStorageTypeResolver = Future<ImageStorageType> Function();

class RestBlobStorageAdapter implements BlobStorageAdapter {
  RestBlobStorageAdapter(
    this._client, {
    ImageStorageTypeResolver? imageStorageTypeResolver,
  }) : _imageStorageTypeResolver =
            imageStorageTypeResolver ?? (() async => ImageStorageType.cloud);

  final DioClient _client;
  final ImageStorageTypeResolver _imageStorageTypeResolver;

  @override
  Future<Map<String, dynamic>> uploadJobImage({
    required String jobId,
    required List<int> content,
    required String segment,
    String? contentType,
  }) async {
    final storageType = await _imageStorageTypeResolver();
    if (storageType == ImageStorageType.local) {
      return _uploadLocalMetadata(
        jobId: jobId,
        content: content,
        segment: segment,
        contentType: contentType,
      );
    }
    return _uploadCloudPresigned(
      jobId: jobId,
      content: content,
      segment: segment,
      contentType: contentType,
    );
  }

  Future<Map<String, dynamic>> _uploadLocalMetadata({
    required String jobId,
    required List<int> content,
    required String segment,
    String? contentType,
  }) async {
    final saved = await LocalImageStorage.saveImage(
      jobId: jobId,
      segment: segment,
      bytes: content,
    );
    final imageId = generateImageId();
    final resolvedContentType = contentType ?? 'image/webp';

    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/jobs/$jobId/images',
        data: {
          'imageId': imageId,
          'segment': segment,
          'checksum': saved.checksum,
          'storageKey': saved.localUri,
          'byteSize': saved.byteSize,
          'contentType': resolvedContentType,
        },
      );
      final data = response.data ?? {};
      return {
        ...data,
        'imageId': data['imageId'] ?? imageId,
        'storageKey': data['storageKey'] ?? saved.localUri,
        'checksum': saved.checksum,
        'localPath': saved.file.path,
        'localUri': saved.localUri,
      };
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  Future<Map<String, dynamic>> _uploadCloudPresigned({
    required String jobId,
    required List<int> content,
    required String segment,
    String? contentType,
  }) async {
    final resolvedContentType = contentType ?? 'image/webp';
    try {
      final presign = await _client.dio.post<Map<String, dynamic>>(
        '/jobs/$jobId/images/presign',
        data: {
          'segment': segment,
          'contentType': resolvedContentType,
          'byteSize': content.length,
        },
      );
      final data = presign.data!;
      final uploadUrl = data['uploadUrl'] as String;
      final imageId = data['imageId'] as String;
      final storageKey = data['storageKey'] as String;

      await Dio().put<void>(
        uploadUrl,
        data: Uint8List.fromList(content),
        options: Options(
          headers: {
            'Content-Type': resolvedContentType,
          },
          responseType: ResponseType.plain,
        ),
      );

      final complete = await _client.dio.post<Map<String, dynamic>>(
        '/jobs/$jobId/images/$imageId/complete',
        data: {
          'segment': segment,
          'storageKey': storageKey,
          'byteSize': content.length,
          'contentType': resolvedContentType,
        },
      );
      return complete.data ?? {};
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }
}
