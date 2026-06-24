import 'dart:convert';

import 'package:api_server/config/env.dart';
import 'package:api_server/storage/minio_blob_storage.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(() {
    Env.load();
  });

  test('uploads bytes, returns key, downloads same bytes', () async {
    final storage = MinioBlobStorage.fromEnv();
    await storage.ensureBucket();

    final key = 'test/blob-storage-${DateTime.now().microsecondsSinceEpoch}.bin';
    final data = utf8.encode('phase-6 blob storage round-trip');

    final returnedKey = await storage.put(key, data, contentType: 'text/plain');
    expect(returnedKey, key);

    final downloaded = await storage.get(key);
    expect(downloaded, data);

    await storage.delete(key);
    expect(
      () => storage.get(key),
      throwsA(isA<Exception>()),
    );
  });
}
