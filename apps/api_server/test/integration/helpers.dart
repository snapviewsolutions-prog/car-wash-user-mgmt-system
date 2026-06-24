import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:api_server/config/env.dart';
import 'package:api_server/db/database.dart';
import 'package:api_server/storage/minio_blob_storage.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';

/// Shared harness for HTTP integration tests against Docker Postgres + MinIO.
class IntegrationHarness {
  IntegrationHarness._({
    required this.baseUrl,
    required this.database,
    required this.ownsServer,
    Process? serverProcess,
  }) : _process = serverProcess;

  final String baseUrl;
  final Database database;
  final bool ownsServer;
  final Process? _process;

  static Future<IntegrationHarness> start({String port = '8080'}) async {
    Env.load();

    final database = await Database.open();
    try {
      await database.connection.execute('SELECT 1');
    } catch (error) {
      await database.close();
      throw Skip('Postgres not available (start infra/docker): $error');
    }

    final storage = MinioBlobStorage.fromEnv();
    try {
      await storage.ensureBucket();
    } catch (error) {
      await database.close();
      throw Skip('MinIO not available (start infra/docker): $error');
    }

    final baseUrl = 'http://127.0.0.1:$port';
    Process? process;
    var ownsServer = false;

    if (!await _isHealthy(baseUrl)) {
      process = await Process.start(
        Platform.executable,
        ['run', 'bin/server.dart'],
        workingDirectory: Directory.current.path,
        environment: {...Platform.environment, 'PORT': port},
      );
      ownsServer = true;

      final ready = await _waitForHealthy(baseUrl);
      if (!ready) {
        process.kill();
        await database.close();
        throw StateError('API server failed to start on $baseUrl');
      }
    }

    return IntegrationHarness._(
      baseUrl: baseUrl,
      database: database,
      ownsServer: ownsServer,
      serverProcess: process,
    );
  }

  Future<void> stop() async {
    _process?.kill();
    await database.close();
  }

  static Future<bool> _isHealthy(String baseUrl) async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 2));
      if (response.statusCode != 200) {
        return false;
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return body['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _waitForHealthy(String baseUrl) async {
    for (var attempt = 0; attempt < 40; attempt++) {
      if (await _isHealthy(baseUrl)) {
        return true;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return false;
  }
}

Future<Map<String, dynamic>> postJson(
  String url,
  Map<String, dynamic> body, {
  Map<String, String>? headers,
}) async {
  final response = await http.post(
    Uri.parse(url),
    headers: {
      'Content-Type': 'application/json',
      ...?headers,
    },
    body: jsonEncode(body),
  );
  return {
    'statusCode': response.statusCode,
    'body': jsonDecode(response.body),
  };
}

Future<Map<String, dynamic>> getJson(
  String url, {
  Map<String, String>? headers,
}) async {
  final response = await http.get(
    Uri.parse(url),
    headers: headers,
  );
  return {
    'statusCode': response.statusCode,
    'body': jsonDecode(response.body),
  };
}
