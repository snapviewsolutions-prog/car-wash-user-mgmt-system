import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'package:flutter_app/core/utils/local_image_storage.dart';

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

  group('LocalImageStorage', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('carwash_local_image');
      PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('saveImage writes structured path and checksum', () async {
      const bytes = [10, 20, 30];
      final result = await LocalImageStorage.saveImage(
        jobId: 'job-42',
        segment: 'front',
        bytes: bytes,
      );

      expect(
        result.localUri,
        'local://carwash_images/job-42/front.webp',
      );
      expect(result.checksum, sha256.convert(bytes).toString());
      expect(await result.file.readAsBytes(), bytes);

      final resolved = await LocalImageStorage.resolveLocalPath(result.localUri);
      expect(resolved, result.file.path);
    });
  });
}
