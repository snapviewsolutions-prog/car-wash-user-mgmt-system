import 'blob_storage_adapter.dart';

/// In-memory blob storage for unit tests.
class MemoryBlobStorage implements BlobStorageAdapter {
  final _objects = <String, List<int>>{};

  @override
  Future<void> delete(String key) async {
    _objects.remove(key);
  }

  @override
  Future<List<int>> get(String key) async {
    final data = _objects[key];
    if (data == null) {
      throw BlobNotFoundException(key);
    }
    return List<int>.from(data);
  }

  @override
  Future<String> put(
    String key,
    List<int> data, {
    String? contentType,
  }) async {
    _objects[key] = List<int>.from(data);
    return key;
  }
}

class BlobNotFoundException implements Exception {
  BlobNotFoundException(this.key);

  final String key;

  @override
  String toString() => 'Blob not found: $key';
}
