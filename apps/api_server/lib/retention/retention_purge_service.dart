import 'package:postgres/postgres.dart';

import '../db/database.dart';
import '../storage/blob_storage_adapter.dart';

/// Rolling-window image retention: per vehicle, cap total bytes in the last
/// [windowDays] at [maxBytesPerVehicle].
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
    final overLimitVehicles = await _findVehiclesOverLimit(windowStart);

    final candidates = <RetentionPurgeCandidate>[];
    var deletedCount = 0;
    var freedBytes = 0;

    for (final vehicle in overLimitVehicles) {
      final vehicleId = vehicle['vehicle_id'] as String;
      final totalBytes = _asInt(vehicle['total_bytes']);
      final purgeCandidates = await _selectPurgeCandidates(
        vehicleId: vehicleId,
        windowStart: windowStart,
        currentTotalBytes: totalBytes,
      );
      candidates.addAll(purgeCandidates);

      if (dryRun) {
        continue;
      }

      for (final candidate in purgeCandidates) {
        await _deleteImage(candidate);
        deletedCount++;
        freedBytes += candidate.byteSize;
      }
    }

    return RetentionPurgeResult(
      windowStart: windowStart,
      vehiclesChecked: await _countVehiclesInWindow(windowStart),
      vehiclesOverLimit: overLimitVehicles.length,
      candidates: candidates,
      deletedCount: deletedCount,
      freedBytes: freedBytes,
      dryRun: dryRun,
    );
  }

  Future<List<Map<String, dynamic>>> _findVehiclesOverLimit(
    DateTime windowStart,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT vehicle_id, SUM(byte_size)::bigint AS total_bytes
        FROM job_images
        WHERE created_at >= @windowStart
        GROUP BY vehicle_id
        HAVING SUM(byte_size) > @maxBytes
        ORDER BY vehicle_id
      '''),
      parameters: {
        'windowStart': windowStart,
        'maxBytes': maxBytesPerVehicle,
      },
    );

    return result.map((row) => row.toColumnMap()).toList();
  }

  Future<int> _countVehiclesInWindow(DateTime windowStart) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT COUNT(DISTINCT vehicle_id)::int AS count
        FROM job_images
        WHERE created_at >= @windowStart
      '''),
      parameters: {'windowStart': windowStart},
    );

    return _asInt(result.first.toColumnMap()['count']);
  }

  Future<List<RetentionPurgeCandidate>> _selectPurgeCandidates({
    required String vehicleId,
    required DateTime windowStart,
    required int currentTotalBytes,
  }) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT image_id, storage_key, byte_size
        FROM job_images
        WHERE vehicle_id = @vehicleId
          AND created_at >= @windowStart
        ORDER BY created_at ASC
      '''),
      parameters: {
        'vehicleId': vehicleId,
        'windowStart': windowStart,
      },
    );

    final candidates = <RetentionPurgeCandidate>[];
    var remainingBytes = currentTotalBytes;

    for (final row in result) {
      if (remainingBytes <= maxBytesPerVehicle) {
        break;
      }

      final map = row.toColumnMap();
      final byteSize = _asInt(map['byte_size']);
      candidates.add(
        RetentionPurgeCandidate(
          vehicleId: vehicleId,
          imageId: map['image_id'] as String,
          storageKey: map['storage_key'] as String,
          byteSize: byteSize,
        ),
      );
      remainingBytes -= byteSize;
    }

    return candidates;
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
