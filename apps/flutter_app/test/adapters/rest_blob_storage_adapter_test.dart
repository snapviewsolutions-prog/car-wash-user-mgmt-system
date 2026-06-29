import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http_mock_adapter/http_mock_adapter.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'package:flutter_app/core/theme/theme_state.dart';
import 'package:flutter_app/core/utils/local_image_storage.dart';
import 'package:flutter_app/data/adapters/rest/dio_client.dart';
import 'package:flutter_app/data/adapters/rest/rest_blob_storage_adapter.dart';

class _FakePathProvider extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  _FakePathProvider(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RestBlobStorageAdapter', () {
    late Directory tempDir;
    late Dio dio;
    late DioAdapter adapter;
    late RestBlobStorageAdapter blobStorage;
    Map<String, dynamic>? capturedBody;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('carwash_blob_test');
      PathProviderPlatform.instance = _FakePathProvider(tempDir.path);

      dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));
      adapter = DioAdapter(dio: dio);
      dio.httpClientAdapter = adapter;
      capturedBody = null;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedBody = options.data as Map<String, dynamic>?;
            handler.next(options);
          },
        ),
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('local mode saves file and posts metadata without image bytes', () async {
      blobStorage = RestBlobStorageAdapter(
        DioClient(dio: dio),
        imageStorageTypeResolver: () async => ImageStorageType.local,
      );

      adapter.onPost(
        '/jobs/job-1/images',
        (server) => server.reply(
          201,
          {
            'imageId': capturedBody?['imageId'] ?? 'img-local',
            'jobId': 'job-1',
            'segment': 'front',
            'storageKey': capturedBody?['storageKey'],
            'byteSize': capturedBody?['byteSize'],
            'checksum': capturedBody?['checksum'],
            'contentType': 'image/webp',
            'createdAt': '2026-06-25T00:00:00.000Z',
          },
        ),
        data: Matchers.any,
      );

      const bytes = [1, 2, 3, 4, 5];
      final result = await blobStorage.uploadJobImage(
        jobId: 'job-1',
        content: bytes,
        segment: 'front',
        contentType: 'image/webp',
      );

      final expectedChecksum = sha256.convert(bytes).toString();
      final expectedFile = File(
        '${tempDir.path}/${LocalImageStorage.imagesDirName}/job-1/front.webp',
      );

      expect(await expectedFile.exists(), isTrue);
      expect(await expectedFile.readAsBytes(), bytes);
      expect(capturedBody, isNotNull);
      expect(capturedBody!.containsKey('contentBase64'), isFalse);
      expect(capturedBody!['segment'], 'front');
      expect(capturedBody!['checksum'], expectedChecksum);
      expect(capturedBody!['storageKey'], LocalImageStorage.localUri('job-1', 'front'));
      expect(capturedBody!['byteSize'], bytes.length);
      expect(capturedBody!['contentType'], 'image/webp');
      expect(result['localPath'], expectedFile.path);
      expect(result['checksum'], expectedChecksum);
    });

    test('cloud mode posts base64 image bytes', () async {
      blobStorage = RestBlobStorageAdapter(
        DioClient(dio: dio),
        imageStorageTypeResolver: () async => ImageStorageType.cloud,
      );

      adapter.onPost(
        '/jobs/job-2/images',
        (server) => server.reply(
          201,
          {
            'imageId': 'img-cloud',
            'jobId': 'job-2',
            'segment': 'rear',
            'storageKey': 'enterprise/jobs/job-2/img-cloud',
            'byteSize': 3,
            'contentType': 'image/jpeg',
            'createdAt': '2026-06-25T00:00:00.000Z',
          },
        ),
        data: Matchers.any,
      );

      const bytes = [9, 8, 7];
      await blobStorage.uploadJobImage(
        jobId: 'job-2',
        content: bytes,
        segment: 'rear',
        contentType: 'image/jpeg',
      );

      expect(capturedBody, isNotNull);
      expect(capturedBody!['contentBase64'], base64Encode(bytes));
      expect(capturedBody!['segment'], 'rear');
      expect(capturedBody!.containsKey('checksum'), isFalse);
    });
  });
}
