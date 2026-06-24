abstract class BlobStorageAdapter {
  Future<Map<String, dynamic>> uploadJobImage({
    required String jobId,
    required List<int> content,
    required String segment,
    String? contentType,
  });
}
