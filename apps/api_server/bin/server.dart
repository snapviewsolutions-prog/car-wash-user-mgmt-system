import 'dart:io';

import 'package:api_server/auth/auth_routes.dart';
import 'package:api_server/auth/auth_service.dart';
import 'package:api_server/centers/center_routes.dart';
import 'package:api_server/centers/center_service.dart';
import 'package:api_server/users/user_routes.dart';
import 'package:api_server/users/user_service.dart';
import 'package:api_server/jobs/job_routes.dart';
import 'package:api_server/jobs/job_service.dart';
import 'package:api_server/vehicles/vehicle_routes.dart';
import 'package:api_server/vehicles/vehicle_service.dart';
import 'package:api_server/images/image_processing_adapter.dart';
import 'package:api_server/images/job_image_service.dart';
import 'package:api_server/storage/minio_blob_storage.dart';
import 'package:api_server/config/env.dart';
import 'package:api_server/db/database.dart';
import 'package:api_server/analytics/analytics_export_service.dart';
import 'package:api_server/analytics/analytics_query_service.dart';
import 'package:api_server/analytics/analytics_routes.dart';
import 'package:api_server/analytics/analytics_service.dart';
import 'package:api_server/patrons/patron_routes.dart';
import 'package:api_server/patrons/patron_service.dart';
import 'package:api_server/patrons/loyalty_service.dart';
import 'package:api_server/discovery/discovery_routes.dart';
import 'package:api_server/discovery/discovery_service.dart';
import 'package:api_server/enterprise/enrollment_service.dart';
import 'package:api_server/enterprise/enterprise_routes.dart';
import 'package:api_server/enterprise/enterprise_service.dart';
import 'package:api_server/license/license_service.dart';
import 'package:api_server/http/json_response.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart';
import 'package:shelf_router/shelf_router.dart';

Future<void> main(List<String> args) async {
  Env.load();
  final database = await Database.open();

  try {
    await database.connection.execute('SELECT 1');
    print('Database connection OK');
  } catch (error) {
    stderr.writeln('Database connection failed: $error');
    exit(1);
  }

  final licenseService = LicenseService(database.holder);
  final authService = AuthService(database.holder, licenseService);
  final enterpriseService = EnterpriseService(database.holder, licenseService);
  final discoveryService = DiscoveryService(database.holder, licenseService);
  final enrollmentService = EnrollmentService();
  final centerService = CenterService(database.holder);
  final userService = UserService(database.holder);
  final analyticsService = AnalyticsService(database.holder);
  final analyticsQueryService = AnalyticsQueryService(database.holder);
  final analyticsExportService = AnalyticsExportService(database.holder);
  final loyaltyService = LoyaltyService(database.holder);
  final patronService = PatronService(database.holder, loyalty: loyaltyService);
  final jobService = JobService(
    database.holder,
    loyalty: loyaltyService,
    patrons: patronService,
  );
  final vehicleService = VehicleService(database.holder, patronService: patronService);
  final blobStorage = MinioBlobStorage.fromEnv();
  try {
    await blobStorage.ensureBucket();
    print('Blob storage OK');
  } catch (error) {
    stderr.writeln('Blob storage setup failed: $error');
    exit(1);
  }

  final imageProcessing = NoOpImageProcessingAdapter();
  final jobImageService = JobImageService(
    database.holder,
    blobStorage,
    imageProcessing,
  );
  final router = Router()
    ..get('/health', (Request request) => _healthHandler(database))
    ..mount(
      '/discovery',
      createDiscoveryRouter(
        discoveryService: discoveryService,
        enrollmentService: enrollmentService,
      ).call,
    )
    ..mount('/auth', createAuthRouter(authService).call)
    ..mount(
      '/enterprise',
      createEnterpriseRouter(
        enterpriseService: enterpriseService,
        enrollmentService: enrollmentService,
        authService: authService,
      ).call,
    )
    ..mount(
      '/centers',
      createCenterRouter(
        centerService: centerService,
        authService: authService,
      ).call,
    )
    ..mount(
      '/users',
      createUserRouter(
        userService: userService,
        authService: authService,
      ).call,
    )
    ..mount(
      '/vehicles',
      createVehicleRouter(
        vehicleService: vehicleService,
        jobImageService: jobImageService,
        authService: authService,
      ).call,
    )
    ..mount(
      '/jobs',
      createJobRouter(
        jobService: jobService,
        jobImageService: jobImageService,
        authService: authService,
      ).call,
    )
    ..mount(
      '/analytics',
      createAnalyticsRouter(
        analyticsService: analyticsService,
        analyticsQueryService: analyticsQueryService,
        analyticsExportService: analyticsExportService,
        authService: authService,
      ).call,
    )
    ..mount(
      '/patrons',
      createPatronRouter(
        patronService: patronService,
        authService: authService,
      ).call,
    );

  final handler = Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(_databaseMiddleware(database))
      .addHandler(router.call);

  final port = int.parse(Platform.environment['PORT'] ?? '8080');
  final server = await serve(handler, InternetAddress.anyIPv4, port);
  print('Server listening on port ${server.port}');

  ProcessSignal.sigint.watch().listen((_) async {
    await database.close();
    await server.close(force: true);
    exit(0);
  });
}

Middleware _databaseMiddleware(Database database) {
  return (Handler inner) {
    return (Request request) async {
      await database.ensureOpen();
      return inner(request);
    };
  };
}

Future<Response> _healthHandler(Database database) async {
  try {
    await database.ensureOpen();
    await database.connection.execute('SELECT 1');
    return jsonResponse(200, {'status': 'ok', 'database': 'ok'});
  } catch (error) {
    return jsonResponse(503, {'status': 'degraded', 'database': error.toString()});
  }
}
