import 'dart:convert';

import 'package:postgres/postgres.dart';

import '../auth/auth_context.dart';
import '../db/database.dart';
import '../images/image_processing_adapter.dart';
import '../storage/blob_storage_adapter.dart';
import '../jobs/job_service.dart';

class JobImageService {
  JobImageService(
    this._connections,
    this._blobStorage,
    this._imageProcessing,
  );

  final ConnectionHolder _connections;
  final BlobStorageAdapter _blobStorage;
  final ImageProcessingAdapter _imageProcessing;
  Connection get _db => _connections.connection;

  Future<Map<String, dynamic>> uploadJobImage({
    required AuthContext auth,
    required String jobId,
    required List<int> content,
    required String segment,
    String? contentType,
  }) async {
    if (segment.trim().isEmpty) {
      throw JobImageValidationException('segment is required');
    }
    if (content.isEmpty) {
      throw JobImageValidationException('image content is empty');
    }

    final job = await _findJob(auth.enterpriseId, jobId);
    if (job == null) {
      throw JobNotFoundException(jobId);
    }

    final status = job['status'] as String;
    if (status == 'Completed') {
      throw JobImageValidationException(
        'Cannot upload images to a completed job.',
      );
    }

    final vehicleId = job['vehicle_id'] as String;
    final imageId = await _nextImageId();
    final storageKey = _buildStorageKey(
      enterpriseId: auth.enterpriseId,
      jobId: jobId,
      imageId: imageId,
    );

    final resolvedContentType = contentType ?? 'image/jpeg';

    await _blobStorage.put(
      storageKey,
      content,
      contentType: resolvedContentType,
    );

    final processing = await _imageProcessing.processImage(
      ImageProcessingRequest(
        imageId: imageId,
        jobId: jobId,
        vehicleId: vehicleId,
        enterpriseId: auth.enterpriseId,
        storageKey: storageKey,
        segment: segment,
        byteSize: content.length,
      ),
    );

    final result = await _db.execute(
      Sql.named('''
        INSERT INTO job_images (
          image_id, job_id, enterprise_id, vehicle_id, storage_key, segment,
          byte_size, content_type
        )
        VALUES (
          @imageId, @jobId, @enterpriseId, @vehicleId, @storageKey, @segment,
          @byteSize, @contentType
        )
        RETURNING image_id, job_id, enterprise_id, vehicle_id, storage_key, segment,
                  byte_size, content_type, created_at
      '''),
      parameters: {
        'imageId': imageId,
        'jobId': jobId,
        'enterpriseId': auth.enterpriseId,
        'vehicleId': vehicleId,
        'storageKey': storageKey,
        'segment': segment,
        'byteSize': content.length,
        'contentType': resolvedContentType,
      },
    );

    final row = result.first.toColumnMap();
    return {
      'imageId': row['image_id'],
      'jobId': row['job_id'],
      'enterpriseId': row['enterprise_id'],
      'vehicleId': row['vehicle_id'],
      'storageKey': row['storage_key'],
      'segment': row['segment'],
      'byteSize': row['byte_size'],
      'contentType': row['content_type'],
      'processingStatus': processing.status,
      'createdAt': _formatTimestamp(row['created_at']),
    };
  }

  Future<List<Map<String, dynamic>>> listImagesForJob(
    AuthContext auth,
    String jobId,
  ) async {
    final job = await _findJob(auth.enterpriseId, jobId);
    if (job == null) {
      throw JobNotFoundException(jobId);
    }

    final result = await _db.execute(
      Sql.named('''
        SELECT image_id, job_id, vehicle_id, segment, byte_size, content_type, created_at
        FROM job_images
        WHERE job_id = @jobId
          AND enterprise_id = @enterpriseId
        ORDER BY created_at
      '''),
      parameters: {
        'jobId': jobId,
        'enterpriseId': auth.enterpriseId,
      },
    );

    return result.map((row) => _mapImageRow(row.toColumnMap())).toList();
  }

  Future<List<Map<String, dynamic>>> listImagesForVehicle(
    AuthContext auth,
    String vehicleId, {
    int limit = 20,
  }) async {
    if (limit < 1 || limit > 100) {
      throw JobImageValidationException('limit must be between 1 and 100');
    }

    final result = await _db.execute(
      Sql.named('''
        SELECT image_id, job_id, vehicle_id, segment, byte_size, content_type, created_at
        FROM job_images
        WHERE vehicle_id = @vehicleId
          AND enterprise_id = @enterpriseId
        ORDER BY created_at DESC
        LIMIT @limit
      '''),
      parameters: {
        'vehicleId': vehicleId,
        'enterpriseId': auth.enterpriseId,
        'limit': limit,
      },
    );

    return result.map((row) => _mapImageRow(row.toColumnMap())).toList();
  }

  Future<Map<String, dynamic>> getJobImageContent(
    AuthContext auth,
    String jobId,
    String imageId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT image_id, job_id, storage_key, content_type, byte_size
        FROM job_images
        WHERE image_id = @imageId
          AND job_id = @jobId
          AND enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {
        'imageId': imageId,
        'jobId': jobId,
        'enterpriseId': auth.enterpriseId,
      },
    );

    if (result.isEmpty) {
      throw JobImageNotFoundException(imageId);
    }

    final row = result.first.toColumnMap();
    final storageKey = row['storage_key'] as String;
    final bytes = await _blobStorage.get(storageKey);

    return {
      'imageId': row['image_id'],
      'jobId': row['job_id'],
      'contentType': row['content_type'] ?? 'image/jpeg',
      'byteSize': bytes.length,
      'contentBase64': base64Encode(bytes),
    };
  }

  Map<String, dynamic> _mapImageRow(Map<String, dynamic> row) {
    return {
      'imageId': row['image_id'],
      'jobId': row['job_id'],
      'vehicleId': row['vehicle_id'],
      'segment': row['segment'],
      'byteSize': row['byte_size'],
      'contentType': row['content_type'] ?? 'image/jpeg',
      'createdAt': _formatTimestamp(row['created_at']),
    };
  }

  Future<Map<String, dynamic>?> _findJob(
    String enterpriseId,
    String jobId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT job_id, enterprise_id, vehicle_id, status
        FROM jobs
        WHERE job_id = @jobId
          AND enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {
        'jobId': jobId,
        'enterpriseId': enterpriseId,
      },
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first.toColumnMap();
  }

  Future<String> _nextImageId() async {
    final result = await _db.execute('SELECT gen_random_uuid()::text AS id');
    return result.first.toColumnMap()['id'] as String;
  }

  String _buildStorageKey({
    required String enterpriseId,
    required String jobId,
    required String imageId,
  }) {
    return '$enterpriseId/jobs/$jobId/$imageId';
  }

  String _formatTimestamp(dynamic value) {
    if (value is DateTime) {
      return value.toUtc().toIso8601String();
    }
    return DateTime.parse(value.toString()).toUtc().toIso8601String();
  }
}

class JobImageNotFoundException implements Exception {
  JobImageNotFoundException(this.imageId);

  final String imageId;
}

class JobImageValidationException implements Exception {
  JobImageValidationException(this.message);

  final String message;
}
