import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:minio/minio.dart';
import 'package:postgres/postgres.dart';

import '../config/env.dart';
import '../db/database.dart';

class AnalyticsExportResult {
  AnalyticsExportResult({
    required this.exportDate,
    required this.jobsRowCount,
    required this.objectKeys,
  });

  final String exportDate;
  final int jobsRowCount;
  final List<String> objectKeys;
}

class AnalyticsExportService {
  AnalyticsExportService(this._connections, {Minio? s3Client, String? analyticsBucket})
      : _s3 = s3Client ?? _buildClient(),
        _analyticsBucket = analyticsBucket ?? Env.s3AnalyticsBucket;

  final ConnectionHolder _connections;
  final Minio _s3;
  final String _analyticsBucket;

  Connection get _db => _connections.connection;

  static Minio _buildClient() {
    final endpoint = Uri.parse(Env.s3Endpoint);
    final useSsl = endpoint.scheme == 'https';
    final port = endpoint.hasPort ? endpoint.port : (useSsl ? 443 : 80);
    return Minio(
      endPoint: endpoint.host,
      port: port,
      accessKey: Env.s3AccessKey,
      secretKey: Env.s3SecretKey,
      useSSL: useSsl,
      pathStyle: true,
    );
  }

  Future<AnalyticsExportResult> exportForDate({DateTime? exportDate}) async {
    final date = _normalizeExportDate(
      exportDate ?? DateTime.now().toUtc().subtract(const Duration(days: 1)),
    );
    final windowStart = DateTime.utc(date.year, date.month, date.day);
    final windowEnd = windowStart.add(const Duration(days: 1));
    final dateLabel = _formatDate(date);

    final jobsRows = await _fetchJobsRows(windowStart, windowEnd, dateLabel);

    await _ensureBucket();

    final keys = <String>[];
    keys.addAll(
      await _uploadGroupedNdjsonGzip(
        rows: jobsRows,
        dataset: 'jobs',
        exportDate: dateLabel,
        scopeField: 'scope_id',
      ),
    );

    return AnalyticsExportResult(
      exportDate: dateLabel,
      jobsRowCount: jobsRows.length,
      objectKeys: keys,
    );
  }

  DateTime _normalizeExportDate(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

  String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _ensureBucket() async {
    final exists = await _s3.bucketExists(_analyticsBucket);
    if (!exists) {
      await _s3.makeBucket(_analyticsBucket);
    }
  }

  Future<List<Map<String, dynamic>>> _fetchJobsRows(
    DateTime start,
    DateTime end,
    String revenueDate,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT
          job_id,
          enterprise_id,
          center_id,
          bay_id,
          vehicle_id,
          vehicle_type,
          job_type,
          status,
          price::float8 AS price,
          amount_paid::float8 AS amount_paid,
          payment_method,
          cash_amount::float8 AS cash_amount,
          upi_amount::float8 AS upi_amount,
          refunded_amount::float8 AS refunded_amount,
          patron_id,
          created_at,
          started_at,
          completed_at,
          expected_delivery_at
        FROM jobs
        WHERE (
          created_at >= @start AND created_at < @end
        ) OR (
          completed_at IS NOT NULL
          AND completed_at >= @start
          AND completed_at < @end
        )
        ORDER BY created_at
      '''),
      parameters: {'start': start, 'end': end},
    );

    return result.map((row) {
      final map = row.toColumnMap();
      final enterpriseId = map['enterprise_id'];
      return {
        'job_id': map['job_id'],
        'scope_id': enterpriseId,
        'enterprise_id': enterpriseId,
        'center_id': map['center_id'],
        'bay_id': map['bay_id'],
        'vehicle_id': map['vehicle_id'],
        'vehicle_type': map['vehicle_type'],
        'job_type': map['job_type'],
        'status': map['status'],
        'price': map['price'],
        'amount_paid': map['amount_paid'],
        'payment_method': map['payment_method'],
        'cash_amount': map['cash_amount'],
        'upi_amount': map['upi_amount'],
        'refunded_amount': map['refunded_amount'],
        'patron_id': map['patron_id'],
        'created_at': _iso(map['created_at']),
        'started_at': _iso(map['started_at']),
        'completed_at': _iso(map['completed_at']),
        'expected_delivery_at': _iso(map['expected_delivery_at']),
        'dt': revenueDate,
      };
    }).toList();
  }

  Future<List<String>> _uploadGroupedNdjsonGzip({
    required List<Map<String, dynamic>> rows,
    required String dataset,
    required String exportDate,
    required String scopeField,
  }) async {
    if (rows.isEmpty) {
      return [];
    }

    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final row in rows) {
      final scopeId = row[scopeField]?.toString() ?? 'unknown';
      grouped.putIfAbsent(scopeId, () => []).add(row);
    }

    final prefix = Env.s3AnalyticsPrefix;
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
    final keys = <String>[];

    for (final entry in grouped.entries) {
      final safeScope = entry.key.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final key =
          '$prefix/scope_id=$safeScope/$dataset/dt=$exportDate/part-$stamp.jsonl.gz';
      final lines = entry.value.map(jsonEncode).join('\n');
      final body = GZipCodec().encode(utf8.encode(lines));
      await _s3.putObject(
        _analyticsBucket,
        key,
        Stream<Uint8List>.value(Uint8List.fromList(body)),
        size: body.length,
        metadata: {'Content-Type': 'application/gzip'},
      );
      keys.add(key);
    }

    return keys;
  }

  String? _iso(dynamic value) {
    if (value == null) {
      return null;
    }
    if (value is DateTime) {
      return value.toUtc().toIso8601String();
    }
    return DateTime.parse(value.toString()).toUtc().toIso8601String();
  }
}
