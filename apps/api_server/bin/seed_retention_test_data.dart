import 'dart:io';

import 'package:api_server/config/env.dart';
import 'package:api_server/db/database.dart';
import 'package:api_server/storage/minio_blob_storage.dart';
import 'package:postgres/postgres.dart';

/// Seeds a vehicle with job images for retention-purge testing.
///
/// Creates on the latest job:
/// - 3 images dated 10 days ago (outside the 7-day window; purged)
/// - 7 images dated 2 days ago (inside the window; 70 MB total → 2 oldest purged)
Future<void> main(List<String> args) async {
  Env.load();
  final database = await Database.open();
  final blobStorage = MinioBlobStorage.fromEnv();
  await blobStorage.ensureBucket();

  const enterpriseId = 'demo-enterprise';
  const centerId = 'demo-center-1';
  const tenMb = 10 * 1024 * 1024;
  const placeholderPayload = [0xFF, 0xD8, 0xFF]; // tiny stub blob

  final now = DateTime.now().toUtc();
  final suffix = now.microsecondsSinceEpoch.toString();
  final vehicleId = 'retention-seed-vehicle-$suffix';
  final jobId = 'retention-seed-job-$suffix';
  final registrationNumber = 'RET-SEED-$suffix';

  try {
    await database.connection.execute(
      Sql.named('''
        INSERT INTO vehicles (
          vehicle_id, enterprise_id, center_id, registration_number,
          make, model, color, created_at
        )
        VALUES (
          @vehicleId, @enterpriseId, @centerId, @registrationNumber,
          'Test', 'Retention', 'Gray', @createdAt
        )
      '''),
      parameters: {
        'vehicleId': vehicleId,
        'enterpriseId': enterpriseId,
        'centerId': centerId,
        'registrationNumber': registrationNumber,
        'createdAt': now.subtract(const Duration(days: 14)),
      },
    );

    await database.connection.execute(
      Sql.named('''
        INSERT INTO jobs (
          job_id, enterprise_id, center_id, vehicle_id, status, created_at
        )
        VALUES (
          @jobId, @enterpriseId, @centerId, @vehicleId, 'Completed', @createdAt
        )
      '''),
      parameters: {
        'jobId': jobId,
        'enterpriseId': enterpriseId,
        'centerId': centerId,
        'vehicleId': vehicleId,
        'createdAt': now.subtract(const Duration(days: 14)),
      },
    );

    var imageIndex = 0;

    Future<void> insertImage({
      required DateTime createdAt,
      required String label,
    }) async {
      final imageId = 'retention-seed-image-$suffix-$imageIndex';
      final storageKey = '$enterpriseId/jobs/$jobId/$imageId';

      await blobStorage.put(storageKey, placeholderPayload, contentType: 'image/jpeg');

      await database.connection.execute(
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
          'byteSize': tenMb,
          'createdAt': createdAt,
        },
      );

      stdout.writeln(
        '  $label image=$imageId created_at=${createdAt.toIso8601String()} '
        'bytes=$tenMb',
      );
      imageIndex++;
    }

    stdout.writeln('Seeded retention test vehicle:');
    stdout.writeln('  vehicle_id=$vehicleId');
    stdout.writeln('  job_id=$jobId');
    stdout.writeln('  registration=$registrationNumber');
    stdout.writeln('');
    stdout.writeln('Expired images (10 days ago, outside 7-day window):');

    for (var i = 0; i < 3; i++) {
      await insertImage(
        createdAt: now.subtract(const Duration(days: 10, hours: 1)).add(
          Duration(minutes: i),
        ),
        label: 'old',
      );
    }

    stdout.writeln('');
    stdout.writeln('Recent images (2 days ago, inside window, 70 MB total):');

    for (var i = 0; i < 7; i++) {
      await insertImage(
        createdAt: now.subtract(const Duration(days: 2)).add(
          Duration(minutes: i),
        ),
        label: 'recent',
      );
    }

    stdout.writeln('');
    stdout.writeln('Run purge:');
    stdout.writeln('  dart run bin/retention_purge.dart --dry-run');
    stdout.writeln('  dart run bin/retention_purge.dart');
    stdout.writeln('');
    stdout.writeln(
      'Expected: 3 expired images + 2 oldest recent images purged (5 total); '
      '5 recent images remain (50 MB).',
    );
  } catch (error, stackTrace) {
    stderr.writeln('Seed failed: $error');
    stderr.writeln(stackTrace);
    exitCode = 1;
  } finally {
    await database.close();
  }
}
