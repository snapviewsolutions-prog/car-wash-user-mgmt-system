abstract class BlobStorageAdapter {
  /// Uploads a job segment photo.
  ///
  /// When [ImageStorageType.local] is active, implementations save bytes on
  /// device and register metadata (checksum, `local://` storage key) with the API.
  /// Cloud mode sends full image bytes via base64.
  Future<Map<String, dynamic>> uploadJobImage({
    required String jobId,
    required List<int> content,
    required String segment,
    String? contentType,
  });
}
