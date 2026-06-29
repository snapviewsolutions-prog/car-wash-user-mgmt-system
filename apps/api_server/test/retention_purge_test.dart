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

      final vehicleCandidates = result.candidates
          .where((candidate) => candidate.vehicleId == fixture.vehicleId)
          .toList();

      expect(result.dryRun, isTrue);
      expect(result.vehiclesOverLimit, greaterThanOrEqualTo(1));
      expect(vehicleCandidates.length, 2);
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

      final vehicleCandidates = result.candidates
          .where((candidate) => candidate.vehicleId == fixture.vehicleId)
          .toList();

      expect(vehicleCandidates.length, 2);
      expect(
        vehicleCandidates.fold<int>(0, (sum, c) => sum + c.byteSize),
        2 * tenMb,
      );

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

    test('purges images older than the 7-day window on the latest job', () async {
      final fixture = await _seedMixedAgeVehicle(
        database.connection,
        blobStorage,
        enterpriseId: enterpriseId,
        centerId: centerId,
        imageByteSize: tenMb,
        oldImageCount: 3,
        recentImageCount: 2,
        oldCreatedAt: fixedNow.subtract(const Duration(days: 10)),
        recentCreatedAt: fixedNow.subtract(const Duration(days: 1)),
      );

      final service = RetentionPurgeService(
        database.holder,
        blobStorage,
        clock: () => fixedNow,
      );

      final result = await service.run(dryRun: false);

      final vehicleCandidates = result.candidates
          .where((candidate) => candidate.vehicleId == fixture.vehicleId)
          .toList();

      expect(vehicleCandidates.length, 3);

      final remainingBytes = await _sumVehicleBytes(
        database.connection,
        fixture.vehicleId,
      );
      expect(remainingBytes, 2 * tenMb);

      for (final imageId in fixture.oldImageIds) {
        final rows = await database.connection.execute(
          Sql.named('SELECT 1 FROM job_images WHERE image_id = @imageId'),
          parameters: {'imageId': imageId},
        );
        expect(rows, isEmpty);
      }

      await _cleanupFixture(database.connection, fixture);
    });

    test('purges images from older jobs, keeping only the latest job', () async {
      final fixture = await _seedMultiJobVehicle(
        database.connection,
        blobStorage,
        enterpriseId: enterpriseId,
        centerId: centerId,
        imageByteSize: tenMb,
        oldJobImageCount: 4,
        latestJobImageCount: 2,
        oldJobCreatedAt: fixedNow.subtract(const Duration(days: 3)),
        latestJobCreatedAt: fixedNow.subtract(const Duration(days: 1)),
      );

      final service = RetentionPurgeService(
        database.holder,
        blobStorage,
        clock: () => fixedNow,
      );

      final result = await service.run(dryRun: false);

      final vehicleCandidates = result.candidates
          .where((candidate) => candidate.vehicleId == fixture.vehicleId)
          .toList();

      expect(vehicleCandidates.length, 4);

      final remainingBytes = await _sumVehicleBytes(
        database.connection,
        fixture.vehicleId,
      );
      expect(remainingBytes, 2 * tenMb);

      for (final imageId in fixture.oldJobImageIds) {
        final rows = await database.connection.execute(
          Sql.named('SELECT 1 FROM job_images WHERE image_id = @imageId'),
          parameters: {'imageId': imageId},
        );
        expect(rows, isEmpty);
      }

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
    this.oldImageIds = const [],
    this.oldJobImageIds = const [],
    this.extraJobIds = const [],
  });

  final String vehicleId;
  final String jobId;
  final List<String> imageIds;
  final List<String> storageKeys;
  final List<String> oldImageIds;
  final List<String> oldJobImageIds;
  final List<String> extraJobIds;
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

  await _insertVehicle(db, vehicleId, enterpriseId, centerId, suffix);
  await _insertJob(
    db: db,
    jobId: jobId,
    enterpriseId: enterpriseId,
    centerId: centerId,
    vehicleId: vehicleId,
    createdAt: createdAt,
  );

  final imageIds = <String>[];
  final storageKeys = <String>[];

  for (var index = 0; index < imageCount; index++) {
    final image = await _insertImage(
      db: db,
      blobStorage: blobStorage,
      enterpriseId: enterpriseId,
      vehicleId: vehicleId,
      jobId: jobId,
      suffix: suffix,
      index: index,
      byteSize: imageByteSize,
      createdAt: createdAt.add(Duration(minutes: index)),
    );
    imageIds.add(image.imageId);
    storageKeys.add(image.storageKey);
  }

  return _RetentionFixture(
    vehicleId: vehicleId,
    jobId: jobId,
    imageIds: imageIds,
    storageKeys: storageKeys,
  );
}

Future<_RetentionFixture> _seedMixedAgeVehicle(
  Connection db,
  MemoryBlobStorage blobStorage, {
  required String enterpriseId,
  required String centerId,
  required int imageByteSize,
  required int oldImageCount,
  required int recentImageCount,
  required DateTime oldCreatedAt,
  required DateTime recentCreatedAt,
}) async {
  final suffix = DateTime.now().microsecondsSinceEpoch.toString();
  final vehicleId = 'retention-test-vehicle-$suffix';
  final jobId = 'retention-test-job-$suffix';

  await _insertVehicle(db, vehicleId, enterpriseId, centerId, suffix);
  await _insertJob(
    db: db,
    jobId: jobId,
    enterpriseId: enterpriseId,
    centerId: centerId,
    vehicleId: vehicleId,
    createdAt: oldCreatedAt,
  );

  final imageIds = <String>[];
  final storageKeys = <String>[];
  final oldImageIds = <String>[];
  var index = 0;

  for (var i = 0; i < oldImageCount; i++) {
    final image = await _insertImage(
      db: db,
      blobStorage: blobStorage,
      enterpriseId: enterpriseId,
      vehicleId: vehicleId,
      jobId: jobId,
      suffix: suffix,
      index: index++,
      byteSize: imageByteSize,
      createdAt: oldCreatedAt.add(Duration(minutes: i)),
    );
    imageIds.add(image.imageId);
    storageKeys.add(image.storageKey);
    oldImageIds.add(image.imageId);
  }

  for (var i = 0; i < recentImageCount; i++) {
    final image = await _insertImage(
      db: db,
      blobStorage: blobStorage,
      enterpriseId: enterpriseId,
      vehicleId: vehicleId,
      jobId: jobId,
      suffix: suffix,
      index: index++,
      byteSize: imageByteSize,
      createdAt: recentCreatedAt.add(Duration(minutes: i)),
    );
    imageIds.add(image.imageId);
    storageKeys.add(image.storageKey);
  }

  return _RetentionFixture(
    vehicleId: vehicleId,
    jobId: jobId,
    imageIds: imageIds,
    storageKeys: storageKeys,
    oldImageIds: oldImageIds,
  );
}

Future<_RetentionFixture> _seedMultiJobVehicle(
  Connection db,
  MemoryBlobStorage blobStorage, {
  required String enterpriseId,
  required String centerId,
  required int imageByteSize,
  required int oldJobImageCount,
  required int latestJobImageCount,
  required DateTime oldJobCreatedAt,
  required DateTime latestJobCreatedAt,
}) async {
  final suffix = DateTime.now().microsecondsSinceEpoch.toString();
  final vehicleId = 'retention-test-vehicle-$suffix';
  final oldJobId = 'retention-test-old-job-$suffix';
  final latestJobId = 'retention-test-latest-job-$suffix';

  await _insertVehicle(db, vehicleId, enterpriseId, centerId, suffix);
  await _insertJob(
    db: db,
    jobId: oldJobId,
    enterpriseId: enterpriseId,
    centerId: centerId,
    vehicleId: vehicleId,
    createdAt: oldJobCreatedAt,
  );
  await _insertJob(
    db: db,
    jobId: latestJobId,
    enterpriseId: enterpriseId,
    centerId: centerId,
    vehicleId: vehicleId,
    createdAt: latestJobCreatedAt,
  );

  final imageIds = <String>[];
  final storageKeys = <String>[];
  final oldJobImageIds = <String>[];
  var index = 0;

  for (var i = 0; i < oldJobImageCount; i++) {
    final image = await _insertImage(
      db: db,
      blobStorage: blobStorage,
      enterpriseId: enterpriseId,
      vehicleId: vehicleId,
      jobId: oldJobId,
      suffix: suffix,
      index: index++,
      byteSize: imageByteSize,
      createdAt: oldJobCreatedAt.add(Duration(minutes: i)),
    );
    imageIds.add(image.imageId);
    storageKeys.add(image.storageKey);
    oldJobImageIds.add(image.imageId);
  }

  for (var i = 0; i < latestJobImageCount; i++) {
    final image = await _insertImage(
      db: db,
      blobStorage: blobStorage,
      enterpriseId: enterpriseId,
      vehicleId: vehicleId,
      jobId: latestJobId,
      suffix: suffix,
      index: index++,
      byteSize: imageByteSize,
      createdAt: latestJobCreatedAt.add(Duration(minutes: i)),
    );
    imageIds.add(image.imageId);
    storageKeys.add(image.storageKey);
  }

  return _RetentionFixture(
    vehicleId: vehicleId,
    jobId: latestJobId,
    imageIds: imageIds,
    storageKeys: storageKeys,
    oldJobImageIds: oldJobImageIds,
    extraJobIds: [oldJobId],
  );
}

Future<void> _insertVehicle(
  Connection db,
  String vehicleId,
  String enterpriseId,
  String centerId,
  String suffix,
) async {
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
}

Future<void> _insertJob({
  required Connection db,
  required String jobId,
  required String enterpriseId,
  required String centerId,
  required String vehicleId,
  required DateTime createdAt,
}) async {
  await db.execute(
    Sql.named('''
      INSERT INTO jobs (
        job_id, enterprise_id, center_id, vehicle_id, status, created_at
      )
      VALUES (
        @jobId, @enterpriseId, @centerId, @vehicleId, 'Pending', @createdAt
      )
    '''),
    parameters: {
      'jobId': jobId,
      'enterpriseId': enterpriseId,
      'centerId': centerId,
      'vehicleId': vehicleId,
      'createdAt': createdAt,
    },
  );
}

class _InsertedImage {
  const _InsertedImage({required this.imageId, required this.storageKey});

  final String imageId;
  final String storageKey;
}

Future<_InsertedImage> _insertImage({
  required Connection db,
  required MemoryBlobStorage blobStorage,
  required String enterpriseId,
  required String vehicleId,
  required String jobId,
  required String suffix,
  required int index,
  required int byteSize,
  required DateTime createdAt,
}) async {
  final imageId = 'retention-test-image-$suffix-$index';
  final storageKey = '$enterpriseId/jobs/$jobId/$imageId';

  await blobStorage.put(storageKey, List<int>.filled(byteSize, index));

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
      'byteSize': byteSize,
      'createdAt': createdAt,
    },
  );

  return _InsertedImage(imageId: imageId, storageKey: storageKey);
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
    Sql.named('DELETE FROM job_images WHERE vehicle_id = @vehicleId'),
    parameters: {'vehicleId': fixture.vehicleId},
  );
  for (final jobId in {fixture.jobId, ...fixture.extraJobIds}) {
    await db.execute(
      Sql.named('DELETE FROM jobs WHERE job_id = @jobId'),
      parameters: {'jobId': jobId},
    );
  }
  await db.execute(
    Sql.named('DELETE FROM vehicles WHERE vehicle_id = @vehicleId'),
    parameters: {'vehicleId': fixture.vehicleId},
  );
}
