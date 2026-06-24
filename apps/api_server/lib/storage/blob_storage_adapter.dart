/// Object storage for job images and other binary assets.
abstract class BlobStorageAdapter {
  /// Stores [data] at [key] and returns the key used.
  Future<String> put(
    String key,
    List<int> data, {
    String? contentType,
  });

  /// Returns the bytes stored at [key].
  Future<List<int>> get(String key);

  /// Deletes the object at [key].
  Future<void> delete(String key);
}
