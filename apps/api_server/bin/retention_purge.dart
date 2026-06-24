import 'dart:io';

import 'package:api_server/config/env.dart';
import 'package:api_server/db/database.dart';
import 'package:api_server/retention/retention_purge_service.dart';
import 'package:api_server/storage/minio_blob_storage.dart';

Future<void> main(List<String> args) async {
  final dryRun = args.contains('--dry-run');

  Env.load();
  final database = await Database.open();
  final blobStorage = MinioBlobStorage.fromEnv();

  try {
    final service = RetentionPurgeService(database.holder, blobStorage);
    final result = await service.run(dryRun: dryRun);

    final mode = dryRun ? 'dry-run' : 'live';
    stdout.writeln('Retention purge ($mode)');
    stdout.writeln(
      'Window start: ${result.windowStart.toUtc().toIso8601String()}',
    );
    stdout.writeln('Vehicles in window: ${result.vehiclesChecked}');
    stdout.writeln('Vehicles over limit: ${result.vehiclesOverLimit}');
    stdout.writeln('Candidates: ${result.candidates.length}');

    for (final candidate in result.candidates) {
      stdout.writeln(
        '  vehicle=${candidate.vehicleId} '
        'image=${candidate.imageId} '
        'bytes=${candidate.byteSize}',
      );
    }

    if (dryRun) {
      stdout.writeln('Dry run complete; no rows or blobs deleted.');
    } else {
      stdout.writeln(
        'Deleted ${result.deletedCount} image(s); '
        'freed ${result.freedBytes} bytes.',
      );
    }
  } catch (error, stackTrace) {
    stderr.writeln('Retention purge failed: $error');
    stderr.writeln(stackTrace);
    exitCode = 1;
  } finally {
    await database.close();
  }
}
