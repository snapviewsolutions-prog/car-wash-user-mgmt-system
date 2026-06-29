import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// Persists compressed job photos under the app documents directory.
abstract final class LocalImageStorage {
  static const imagesDirName = 'carwash_images';
  static const localScheme = 'local://';

  /// Builds a device-independent reference stored in cloud metadata.
  static String localUri(String jobId, String segment) =>
      '$localScheme$imagesDirName/$jobId/$segment.webp';

  static bool isLocalUri(String? value) =>
      value != null && value.startsWith(localScheme);

  static Future<File> imageFile(String jobId, String segment) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$imagesDirName/$jobId/$segment.webp');
  }

  static Future<String> resolveLocalPath(String localUri) async {
    if (!isLocalUri(localUri)) {
      throw ArgumentError.value(localUri, 'localUri', 'Expected a local:// URI');
    }
    final relative = localUri.substring(LocalImageStorage.localScheme.length);
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}/$relative';
  }

  static String checksumFor(List<int> bytes) =>
      sha256.convert(bytes).toString();

  static Future<LocalImageSaveResult> saveImage({
    required String jobId,
    required String segment,
    required List<int> bytes,
  }) async {
    final file = await imageFile(jobId, segment);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return LocalImageSaveResult(
      file: file,
      localUri: localUri(jobId, segment),
      checksum: checksumFor(bytes),
      byteSize: bytes.length,
    );
  }
}

class LocalImageSaveResult {
  const LocalImageSaveResult({
    required this.file,
    required this.localUri,
    required this.checksum,
    required this.byteSize,
  });

  final File file;
  final String localUri;
  final String checksum;
  final int byteSize;
}

String generateImageId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20, 32)}';
}
