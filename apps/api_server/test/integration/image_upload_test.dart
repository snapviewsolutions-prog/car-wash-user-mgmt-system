@Tags(['integration'])
library;

import 'package:api_server/auth/auth_context.dart';
import 'package:api_server/config/env.dart';
import 'package:api_server/db/database.dart';
import 'package:api_server/images/image_processing_adapter.dart';
import 'package:api_server/images/job_image_service.dart';
import 'package:api_server/jobs/job_service.dart';
import 'package:api_server/storage/minio_blob_storage.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

/// Tracks whether any external image-processing HTTP would be invoked.
class SpyImageProcessingAdapter implements ImageProcessingAdapter {
  int callCount = 0;
  ImageProcessingRequest? lastRequest;

  @override
  Future<ImageProcessingResult> processImage(
    ImageProcessingRequest request,
  ) async {
    callCount++;
    lastRequest = request;
    return const ImageProcessingResult(status: 'stored');
  }
}

void main() {
  group('ImageProcessingAdapter', () {
    test('no-op returns stored without side effects', () async {
      final adapter = NoOpImageProcessingAdapter();
      final result = await adapter.processImage(
        const ImageProcessingRequest(
          imageId: 'img-1',
          jobId: 'job-1',
          vehicleId: 'veh-1',
          enterpriseId: 'ent-1',
          storageKey: 'ent-1/jobs/job-1/img-1',
          segment: 'front',
          byteSize: 4,
        ),
      );

      expect(result.status, 'stored');
    });
  });

  group('job image upload integration', () {
    late Database database;
    late MinioBlobStorage blobStorage;
    late SpyImageProcessingAdapter imageProcessing;
    late JobImageService jobImageService;
    late JobService jobService;

    setUpAll(() async {
      Env.load();
      database = await Database.open();
      blobStorage = MinioBlobStorage.fromEnv();
      try {
        await blobStorage.ensureBucket();
      } catch (error) {
        throw Skip('MinIO not available (start infra/docker): $error');
      }
      imageProcessing = SpyImageProcessingAdapter();
      jobImageService = JobImageService(
        database.holder,
        blobStorage,
        imageProcessing,
      );
      jobService = JobService(database.holder);
    });

    tearDownAll(() async {
      await database.close();
    });

    test('upload persists metadata and blob without external URLs', () async {
      final auth = const AuthContext(
        userId: 'demo-user-tech',
        enterpriseId: 'demo-enterprise',
        role: 'TECHNICIAN',
        centerId: 'demo-center-1',
      );

      final vehicleResult = await database.connection.execute(
        Sql.named('''
        INSERT INTO vehicles (
          vehicle_id, enterprise_id, center_id, registration_number
        )
        VALUES (
          @vehicleId, @enterpriseId, @centerId, @registrationNumber
        )
        ON CONFLICT (enterprise_id, registration_number) DO UPDATE
        SET registration_number = EXCLUDED.registration_number
        RETURNING vehicle_id
        '''),
        parameters: {
          'vehicleId': 'phase6-test-vehicle',
          'enterpriseId': auth.enterpriseId,
          'centerId': auth.centerId,
          'registrationNumber':
              'PHASE6-${DateTime.now().microsecondsSinceEpoch}',
        },
      );
      final vehicleId =
          vehicleResult.first.toColumnMap()['vehicle_id'] as String;

      final job = await jobService.createJob(
        auth: auth,
        vehicleId: vehicleId,
        centerId: auth.centerId!,
      );
      final jobId = job['jobId'] as String;

      final content = [0x89, 0x50, 0x4E, 0x47];
      final image = await jobImageService.uploadJobImage(
        auth: auth,
        jobId: jobId,
        content: content,
        segment: 'front',
        contentType: 'image/png',
      );

      expect(image['imageId'], isNotEmpty);
      expect(image['storageKey'], isNotEmpty);
      expect(image['processingStatus'], 'stored');
      expect(imageProcessing.callCount, 1);
      expect(imageProcessing.lastRequest?.segment, 'front');

      final storageKey = image['storageKey'] as String;
      final storedBytes = await blobStorage.get(storageKey);
      expect(storedBytes, content);

      await database.connection.execute(
        Sql.named('''
        DELETE FROM job_images WHERE job_id = @jobId
        '''),
        parameters: {'jobId': jobId},
      );
      await database.connection.execute(
        Sql.named('''
        DELETE FROM jobs WHERE job_id = @jobId
        '''),
        parameters: {'jobId': jobId},
      );
      await database.connection.execute(
        Sql.named('''
        DELETE FROM vehicles WHERE vehicle_id = @vehicleId
        '''),
        parameters: {'vehicleId': vehicleId},
      );
    });
  });
}
