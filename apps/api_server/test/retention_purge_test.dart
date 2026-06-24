import 'package:api_server/config/env.dart';
import 'package:api_server/db/database.dart';
import 'package:api_server/retention/retention_purge_service.dart';
import 'package:api_server/storage/memory_blob_storage.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

void main() {
  group('RetentionPurgeService', () {
    late Database database;
    late MemoryBlobStorage blobStorage;
    late DateTime fixedNow;

    const enterpriseId = 'demo-enterprise';
    const centerId = 'demo-center-1';
    const tenMb = 10 * 1024 * 1024;

    setUpAll(() async {
      Env.load();
      database = await Database.open();
      blobStorage = MemoryBlobStorage();
      fixedNow = DateTime.utc(2026, 6, 21, 12);
    });

    tearDownAll(() async {
      await database.close();
    });

    test('dry-run reports candidates without deleting rows or blobs', () async {
      final fixture = await _seedOverLimitVehicle(
        database.connection,
        blobStorage,
        enterpriseId: enterpriseId,
        centerId: centerId,
        imageByteSize: tenMb,
        imageCount: 7,
        createdAt: fixedNow.subtract(const Duration(days: 1)),
      );

      final service = RetentionPurgeService(
        database.holder,
        blobStorage,
        clock: () => fixedNow,
      );

      final result = await service.run(dryRun: true);

      expect(result.dryRun, isTrue);
      expect(result.vehiclesOverLimit, 1);
      expect(result.candidates.length, 2);
      expect(result.deletedCount, 0);

      final remainingBytes = await _sumVehicleBytes(
        database.connection,
        fixture.vehicleId,
      );
      expect(remainingBytes, 7 * tenMb);
      expect(await blobStorage.get(fixture.storageKeys.first), isNotEmpty);

      await _cleanupFixture(database.connection, fixture);
    });

    test('live purge deletes oldest images until vehicle is under 50 MB', () async {
      final fixture = await _seedOverLimitVehicle(
        database.connection,
        blobStorage,
        enterpriseId: enterpriseId,
        centerId: centerId,
        imageByteSize: tenMb,
        imageCount: 7,
        createdAt: fixedNow.subtract(const Duration(days: 1)),
      );

      final service = RetentionPurgeService(
        database.holder,
        blobStorage,
        clock: () => fixedNow,
      );

      final result = await service.run(dryRun: false);

      expect(result.deletedCount, 2);
      expect(result.freedBytes, 2 * tenMb);

      final remainingBytes = await _sumVehicleBytes(
        database.connection,
        fixture.vehicleId,
      );
      expect(remainingBytes, lessThanOrEqualTo(50 * 1024 * 1024));

      for (final imageId in fixture.imageIds.take(2)) {
        final rows = await database.connection.execute(
          Sql.named(
            'SELECT 1 FROM job_images WHERE image_id = @imageId',
          ),
          parameters: {'imageId': imageId},
        );
        expect(rows, isEmpty);
      }

      expect(
        () => blobStorage.get(fixture.storageKeys.first),
        throwsA(isA<Exception>()),
      );

      await _cleanupFixture(database.connection, fixture);
    });
  });
}

class _RetentionFixture {
  _RetentionFixture({
    required this.vehicleId,
    required this.jobId,
    required this.imageIds,
    required this.storageKeys,
  });

  final String vehicleId;
  final String jobId;
  final List<String> imageIds;
  final List<String> storageKeys;
}

Future<_RetentionFixture> _seedOverLimitVehicle(
  Connection db,
  MemoryBlobStorage blobStorage, {
  required String enterpriseId,
  required String centerId,
  required int imageByteSize,
  required int imageCount,
  required DateTime createdAt,
}) async {
  final suffix = DateTime.now().microsecondsSinceEpoch.toString();
  final vehicleId = 'retention-test-vehicle-$suffix';
  final jobId = 'retention-test-job-$suffix';

  await db.execute(
    Sql.named('''
      INSERT INTO vehicles (
        vehicle_id, enterprise_id, center_id, registration_number
      )
      VALUES (
        @vehicleId, @enterpriseId, @centerId, @registrationNumber
      )
    '''),
    parameters: {
      'vehicleId': vehicleId,
      'enterpriseId': enterpriseId,
      'centerId': centerId,
      'registrationNumber': 'RET-$suffix',
    },
  );

  await db.execute(
    Sql.named('''
      INSERT INTO jobs (
        job_id, enterprise_id, center_id, vehicle_id, status
      )
      VALUES (
        @jobId, @enterpriseId, @centerId, @vehicleId, 'Pending'
      )
    '''),
    parameters: {
      'jobId': jobId,
      'enterpriseId': enterpriseId,
      'centerId': centerId,
      'vehicleId': vehicleId,
    },
  );

  final imageIds = <String>[];
  final storageKeys = <String>[];

  for (var index = 0; index < imageCount; index++) {
    final imageId = 'retention-test-image-$suffix-$index';
    final storageKey = '$enterpriseId/jobs/$jobId/$imageId';
    final createdAtOffset = createdAt.add(Duration(minutes: index));

    await blobStorage.put(storageKey, List<int>.filled(imageByteSize, index));

    await db.execute(
      Sql.named('''
        INSERT INTO job_images (
          image_id, job_id, enterprise_id, vehicle_id, storage_key,
          segment, byte_size, created_at
        )
        VALUES (
          @imageId, @jobId, @enterpriseId, @vehicleId, @storageKey,
          @segment, @byteSize, @createdAt
        )
      '''),
      parameters: {
        'imageId': imageId,
        'jobId': jobId,
        'enterpriseId': enterpriseId,
        'vehicleId': vehicleId,
        'storageKey': storageKey,
        'segment': 'front',
        'byteSize': imageByteSize,
        'createdAt': createdAtOffset,
      },
    );

    imageIds.add(imageId);
    storageKeys.add(storageKey);
  }

  return _RetentionFixture(
    vehicleId: vehicleId,
    jobId: jobId,
    imageIds: imageIds,
    storageKeys: storageKeys,
  );
}

Future<int> _sumVehicleBytes(Connection db, String vehicleId) async {
  final result = await db.execute(
    Sql.named('''
      SELECT COALESCE(SUM(byte_size), 0)::bigint AS total_bytes
      FROM job_images
      WHERE vehicle_id = @vehicleId
    '''),
    parameters: {'vehicleId': vehicleId},
  );

  final value = result.first.toColumnMap()['total_bytes'];
  if (value is int) {
    return value;
  }
  if (value is BigInt) {
    return value.toInt();
  }
  return int.parse(value.toString());
}

Future<void> _cleanupFixture(Connection db, _RetentionFixture fixture) async {
  await db.execute(
    Sql.named('DELETE FROM job_images WHERE job_id = @jobId'),
    parameters: {'jobId': fixture.jobId},
  );
  await db.execute(
    Sql.named('DELETE FROM jobs WHERE job_id = @jobId'),
    parameters: {'jobId': fixture.jobId},
  );
  await db.execute(
    Sql.named('DELETE FROM vehicles WHERE vehicle_id = @vehicleId'),
    parameters: {'vehicleId': fixture.vehicleId},
  );
}
