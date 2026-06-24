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
}
