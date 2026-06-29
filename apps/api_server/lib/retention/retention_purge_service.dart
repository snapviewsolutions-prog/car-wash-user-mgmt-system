import 'package:postgres/postgres.dart';

import '../db/database.dart';
import '../storage/blob_storage_adapter.dart';

/// Per vehicle, retain only images from the latest job within a rolling
/// [windowDays] window, capped at [maxBytesPerVehicle]. All other images are
/// purged (older jobs, outside the window, or oldest over the byte cap).
class RetentionPurgeService {
  RetentionPurgeService(
    this._connections,
    this._blobStorage, {
    this.windowDays = defaultWindowDays,
    this.maxBytesPerVehicle = defaultMaxBytesPerVehicle,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const int defaultWindowDays = 7;
  static const int defaultMaxBytesPerVehicle = 50 * 1024 * 1024;

  final ConnectionHolder _connections;
  final BlobStorageAdapter _blobStorage;
  final int windowDays;
  final int maxBytesPerVehicle;
  final DateTime Function() _clock;
  Connection get _db => _connections.connection;

  Future<RetentionPurgeResult> run({bool dryRun = false}) async {
    final windowStart = _clock().toUtc().subtract(Duration(days: windowDays));
    final vehicleIds = await _findVehiclesWithImages();

    final candidates = <RetentionPurgeCandidate>[];
    var deletedCount = 0;
    var freedBytes = 0;
    var vehiclesOverLimit = 0;

    for (final vehicleId in vehicleIds) {
      final latestJobId = await _findLatestJobId(vehicleId);
      if (latestJobId == null) {
        continue;
      }

      final images = await _listVehicleImages(vehicleId);
      final vehicleCandidates = _selectPurgeCandidates(
        vehicleId: vehicleId,
        latestJobId: latestJobId,
        windowStart: windowStart,
        images: images,
      );

      if (_inWindowLatestJobBytes(images, latestJobId, windowStart) >
          maxBytesPerVehicle) {
        vehiclesOverLimit++;
      }

      candidates.addAll(vehicleCandidates);

      if (dryRun) {
        continue;
      }

      for (final candidate in vehicleCandidates) {
        await _deleteImage(candidate);
        deletedCount++;
        freedBytes += candidate.byteSize;
      }
    }

    return RetentionPurgeResult(
      windowStart: windowStart,
      vehiclesChecked: vehicleIds.length,
      vehiclesOverLimit: vehiclesOverLimit,
      candidates: candidates,
      deletedCount: deletedCount,
      freedBytes: freedBytes,
      dryRun: dryRun,
    );
  }

  int _inWindowLatestJobBytes(
    List<_VehicleImage> images,
    String latestJobId,
    DateTime windowStart,
  ) {
    return images
        .where(
          (image) =>
              image.jobId == latestJobId && !image.createdAt.isBefore(windowStart),
        )
        .fold<int>(0, (sum, image) => sum + image.byteSize);
  }

  List<RetentionPurgeCandidate> _selectPurgeCandidates({
    required String vehicleId,
    required String latestJobId,
    required DateTime windowStart,
    required List<_VehicleImage> images,
  }) {
    final candidates = <RetentionPurgeCandidate>[];
    final keepers = <_VehicleImage>[];

    for (final image in images) {
      if (image.jobId != latestJobId || image.createdAt.isBefore(windowStart)) {
        candidates.add(image.toCandidate());
      } else {
        keepers.add(image);
      }
    }

    var remainingBytes = keepers.fold<int>(
      0,
      (sum, image) => sum + image.byteSize,
    );

    for (final keeper in keepers) {
      if (remainingBytes <= maxBytesPerVehicle) {
        break;
      }

      candidates.add(keeper.toCandidate());
      remainingBytes -= keeper.byteSize;
    }

    return candidates;
  }

  Future<List<String>> _findVehiclesWithImages() async {
    final result = await _db.execute(
      Sql('''
        SELECT DISTINCT vehicle_id
        FROM job_images
        ORDER BY vehicle_id
      '''),
    );

    return result
        .map((row) => row.toColumnMap()['vehicle_id'] as String)
        .toList();
  }

  Future<String?> _findLatestJobId(String vehicleId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT job_id
        FROM jobs
        WHERE vehicle_id = @vehicleId
        ORDER BY created_at DESC
        LIMIT 1
      '''),
      parameters: {'vehicleId': vehicleId},
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first.toColumnMap()['job_id'] as String;
  }

  Future<List<_VehicleImage>> _listVehicleImages(String vehicleId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT image_id, job_id, storage_key, byte_size, created_at
        FROM job_images
        WHERE vehicle_id = @vehicleId
        ORDER BY created_at ASC
      '''),
      parameters: {'vehicleId': vehicleId},
    );

    return result.map((row) {
      final map = row.toColumnMap();
      return _VehicleImage(
        vehicleId: vehicleId,
        jobId: map['job_id'] as String,
        imageId: map['image_id'] as String,
        storageKey: map['storage_key'] as String,
        byteSize: _asInt(map['byte_size']),
        createdAt: map['created_at'] as DateTime,
      );
    }).toList();
  }

  Future<void> _deleteImage(RetentionPurgeCandidate candidate) async {
    try {
      await _blobStorage.delete(candidate.storageKey);
    } catch (_) {
      // Blob may already be gone; still remove the DB row.
    }

    await _db.execute(
      Sql.named('DELETE FROM job_images WHERE image_id = @imageId'),
      parameters: {'imageId': candidate.imageId},
    );
  }

  int _asInt(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is BigInt) {
      return value.toInt();
    }
    return int.parse(value.toString());
  }
}

class _VehicleImage {
  const _VehicleImage({
    required this.vehicleId,
    required this.jobId,
    required this.imageId,
    required this.storageKey,
    required this.byteSize,
    required this.createdAt,
  });

  final String vehicleId;
  final String jobId;
  final String imageId;
  final String storageKey;
  final int byteSize;
  final DateTime createdAt;

  RetentionPurgeCandidate toCandidate() => RetentionPurgeCandidate(
        vehicleId: vehicleId,
        imageId: imageId,
        storageKey: storageKey,
        byteSize: byteSize,
      );
}

class RetentionPurgeCandidate {
  const RetentionPurgeCandidate({
    required this.vehicleId,
    required this.imageId,
    required this.storageKey,
    required this.byteSize,
  });

  final String vehicleId;
  final String imageId;
  final String storageKey;
  final int byteSize;
}

class RetentionPurgeResult {
  const RetentionPurgeResult({
    required this.windowStart,
    required this.vehiclesChecked,
    required this.vehiclesOverLimit,
    required this.candidates,
    required this.deletedCount,
    required this.freedBytes,
    required this.dryRun,
  });

  final DateTime windowStart;
  final int vehiclesChecked;
  final int vehiclesOverLimit;
  final List<RetentionPurgeCandidate> candidates;
  final int deletedCount;
  final int freedBytes;
  final bool dryRun;
}
