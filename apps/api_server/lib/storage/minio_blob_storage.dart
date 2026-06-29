import 'dart:typed_data';

import 'package:minio/minio.dart';

import '../config/env.dart';
import 'blob_storage_adapter.dart';
import 'memory_blob_storage.dart';

class MinioBlobStorage implements BlobStorageAdapter {
  MinioBlobStorage({
    required Minio client,
    required String bucket,
    this.imageStorageClass,
  })  : _client = client,
        _bucket = bucket;

  factory MinioBlobStorage.fromEnv() {
    final endpoint = Uri.parse(Env.s3Endpoint);
    final useSsl = endpoint.scheme == 'https';
    final port = endpoint.hasPort
        ? endpoint.port
        : (useSsl ? 443 : 80);

    return MinioBlobStorage(
      client: Minio(
        endPoint: endpoint.host,
        port: port,
        accessKey: Env.s3AccessKey,
        secretKey: Env.s3SecretKey,
        useSSL: useSsl,
        pathStyle: true,
      ),
      bucket: Env.s3Bucket,
      imageStorageClass: Env.effectiveImageStorageClass,
    );
  }

  final Minio _client;
  final String _bucket;
  final String? imageStorageClass;

  Future<void> ensureBucket() async {
    final exists = await _client.bucketExists(_bucket);
    if (!exists) {
      await _client.makeBucket(_bucket);
    }
  }

  @override
  Future<void> delete(String key) async {
    await _client.removeObject(_bucket, key);
  }

  @override
  Future<List<int>> get(String key) async {
    try {
      final stream = await _client.getObject(_bucket, key);
      final chunks = await stream.toList();
      return chunks.expand((chunk) => chunk).toList();
    } on MinioS3Error catch (error) {
      if (error.error?.code == 'NoSuchKey') {
        throw BlobNotFoundException(key);
      }
      rethrow;
    }
  }

  @override
  Future<String> put(
    String key,
    List<int> data, {
    String? contentType,
  }) async {
    final metadata = <String, String>{};
    if (contentType != null && contentType.isNotEmpty) {
      metadata['Content-Type'] = contentType;
    }
    final storageClass = imageStorageClass;
    if (storageClass != null && storageClass.isNotEmpty) {
      metadata['x-amz-storage-class'] = storageClass;
    }

    await _client.putObject(
      _bucket,
      key,
      Stream<Uint8List>.value(Uint8List.fromList(data)),
      size: data.length,
      metadata: metadata.isEmpty ? null : metadata,
    );

    return key;
  }
}
