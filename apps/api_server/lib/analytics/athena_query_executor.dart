import 'dart:async';

import 'package:aws_client/athena_2017_05_18.dart';

import '../config/env.dart';

/// Runs Presto-compatible SQL on AWS Athena and returns row maps keyed by column name.
class AthenaQueryExecutor {
  AthenaQueryExecutor({Athena? client}) : _client = client ?? _buildClient();

  final Athena _client;

  static Athena _buildClient() {
    final region = Env.awsRegion!;
    final accessKey = Env.awsAccessKey;
    final secretKey = Env.awsSecretKey;
    return Athena(
      region: region,
      credentials: accessKey != null && secretKey != null
          ? AwsClientCredentials(accessKey: accessKey, secretKey: secretKey)
          : null,
    );
  }

  static bool get isConfigured => Env.athenaEnabled;

  Future<List<Map<String, String?>>> execute(String sql) async {
    final start = await _client.startQueryExecution(
      queryString: sql,
      queryExecutionContext: QueryExecutionContext(
        database: Env.athenaDatabase!,
      ),
      resultConfiguration: ResultConfiguration(
        outputLocation: Env.athenaOutputLocation!,
      ),
      workGroup: Env.athenaWorkgroup!,
    );

    final queryId = start.queryExecutionId;
    if (queryId == null || queryId.isEmpty) {
      throw AthenaQueryException('Athena did not return a query execution id');
    }

    await _waitForCompletion(queryId);

    final rows = <Map<String, String?>>[];
    String? nextToken;
    List<String> columnNames = [];

    do {
      final page = await _client.getQueryResults(
        queryExecutionId: queryId,
        nextToken: nextToken,
      );
      final resultRows = page.resultSet?.rows ?? [];
      for (var i = 0; i < resultRows.length; i++) {
        final row = resultRows[i];
        final data = row.data ?? [];
        if (columnNames.isEmpty) {
          columnNames = [
            for (final cell in data)
              cell.varCharValue ?? 'col',
          ];
          continue;
        }
        rows.add({
          for (var c = 0; c < columnNames.length && c < data.length; c++)
            columnNames[c]: data[c].varCharValue,
        });
      }
      nextToken = page.nextToken;
    } while (nextToken != null && nextToken.isNotEmpty);

    return rows;
  }

  Future<void> _waitForCompletion(String queryId) async {
    const maxAttempts = 120;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final status = await _client.getQueryExecution(queryExecutionId: queryId);
      final state = status.queryExecution?.status?.state;
      if (state == QueryExecutionState.succeeded) {
        return;
      }
      if (state == QueryExecutionState.failed ||
          state == QueryExecutionState.cancelled) {
        final reason = status.queryExecution?.status?.stateChangeReason;
        throw AthenaQueryException(
          'Athena query $state: ${reason ?? 'unknown error'}',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    throw AthenaQueryException('Athena query timed out');
  }
}

class AthenaQueryException implements Exception {
  AthenaQueryException(this.message);

  final String message;

  @override
  String toString() => message;
}
