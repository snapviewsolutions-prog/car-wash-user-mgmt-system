import 'dart:io';

import 'package:dotenv/dotenv.dart';

class Env {
  static late final DotEnv _env;

  static void load() {
    _env = DotEnv(includePlatformEnvironment: true);
    if (File('.env').existsSync()) {
      _env.load(['.env']);
    }
  }

  static String get databaseUrl {
    final value = _env['DATABASE_URL'];
    if (value == null || value.isEmpty) {
      throw StateError('DATABASE_URL is not set');
    }
    return value;
  }

  static String get jwtSecret {
    final value = _env['JWT_SECRET'];
    if (value == null || value.isEmpty) {
      throw StateError('JWT_SECRET is not set');
    }
    return value;
  }

  static String get jwtRefreshSecret =>
      _env['JWT_REFRESH_SECRET'] ?? '${jwtSecret}_refresh';

  static int get accessTokenTtlSeconds =>
      int.tryParse(_env['JWT_ACCESS_TTL_SECONDS'] ?? '') ?? 86400;

  static int get refreshTokenTtlSeconds =>
      int.tryParse(_env['JWT_REFRESH_TTL_SECONDS'] ?? '') ?? 2592000;

  static String get s3Endpoint {
    final value = _env['S3_ENDPOINT'];
    if (value == null || value.isEmpty) {
      throw StateError('S3_ENDPOINT is not set');
    }
    return value;
  }

  static String get s3AccessKey {
    final value = _env['S3_ACCESS_KEY'];
    if (value == null || value.isEmpty) {
      throw StateError('S3_ACCESS_KEY is not set');
    }
    return value;
  }

  static String get s3SecretKey {
    final value = _env['S3_SECRET_KEY'];
    if (value == null || value.isEmpty) {
      throw StateError('S3_SECRET_KEY is not set');
    }
    return value;
  }

  static String get s3Bucket {
    final value = _env['S3_BUCKET'];
    if (value == null || value.isEmpty) {
      throw StateError('S3_BUCKET is not set');
    }
    return value;
  }

  /// `local` (default with MinIO) or `aws` for real S3 / Glacier tiers.
  static String get storageBackend =>
      (_env['STORAGE_BACKEND'] ?? 'local').trim().toLowerCase();

  /// Applied on image upload when [storageBackend] is `aws`. Ignored for local MinIO.
  static String get s3ImageStorageClass =>
      (_env['S3_IMAGE_STORAGE_CLASS'] ?? 'GLACIER_IR').trim().toUpperCase();

  /// Analytics datasets bucket. Defaults to [s3Bucket] (local MinIO uses prefix only).
  static String get s3AnalyticsBucket =>
      (_env['S3_ANALYTICS_BUCKET'] ?? s3Bucket).trim();

  static String get s3AnalyticsPrefix =>
      (_env['S3_ANALYTICS_PREFIX'] ?? 'analytics').replaceAll(RegExp(r'^/+|/+$'), '');

  static String? get analyticsExportSchedulerSecret {
    final value = _env['ANALYTICS_EXPORT_SCHEDULER_SECRET']?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  static String? get awsRegion {
    final value = _env['AWS_REGION']?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  static String? get awsAccessKey {
    final value = _env['AWS_ACCESS_KEY_ID']?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  static String? get awsSecretKey {
    final value = _env['AWS_SECRET_ACCESS_KEY']?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  static String? get athenaDatabase {
    final value = _env['ATHENA_DATABASE']?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  static String? get athenaWorkgroup {
    final value = _env['ATHENA_WORKGROUP']?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  static String? get athenaOutputLocation {
    final value = _env['ATHENA_OUTPUT_LOCATION']?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  static String get athenaJobsTable =>
      (_env['ATHENA_JOBS_TABLE'] ?? 'carwash_jobs').trim();

  /// True when all required Athena settings are present.
  static bool get athenaEnabled =>
      awsRegion != null &&
      athenaDatabase != null &&
      athenaWorkgroup != null &&
      athenaOutputLocation != null &&
      (awsAccessKey != null && awsSecretKey != null || _useIamRole());

  /// Local/test fallback only — dashboard UI still requires [athenaEnabled].
  static bool get analyticsUsePostgresDev =>
      (_env['ANALYTICS_USE_POSTGRES_DEV'] ?? 'false').trim().toLowerCase() ==
      'true';

  static bool _useIamRole() {
    // ECS/EC2/Lambda tasks use instance/task role credentials when keys are omitted.
    return awsAccessKey == null && awsSecretKey == null;
  }

  static bool get isLocalObjectStorage {
    if (storageBackend == 'local') {
      return true;
    }
    final host = Uri.tryParse(s3Endpoint)?.host.toLowerCase() ?? '';
    return host == 'localhost' ||
        host == '127.0.0.1' ||
        host == 'minio' ||
        host.endsWith('.local');
  }

  /// Storage class header for PutObject, or null when using local MinIO.
  static String? get effectiveImageStorageClass {
    if (isLocalObjectStorage) {
      return null;
    }
    final value = s3ImageStorageClass;
    if (value.isEmpty || value == 'STANDARD') {
      return null;
    }
    return value;
  }

  /// Public API URL returned in discovery when tenant row has no override.
  static String get publicApiBaseUrl {
    final value = _env['PUBLIC_API_BASE_URL']?.trim();
    if (value != null && value.isNotEmpty) {
      return value.replaceAll(RegExp(r'/+$'), '');
    }
    return 'http://127.0.0.1:8080';
  }
}
