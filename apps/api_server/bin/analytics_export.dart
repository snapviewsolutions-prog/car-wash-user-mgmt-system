import 'dart:io';

import 'package:api_server/analytics/analytics_export_service.dart';
import 'package:api_server/config/env.dart';
import 'package:api_server/db/database.dart';

Future<void> main(List<String> args) async {
  Env.load();
  final exportDateArg = _readArgValue(args, '--date');
  final exportDate = exportDateArg == null
      ? null
      : DateTime.parse('${exportDateArg.trim()}T00:00:00.000Z');

  final database = await Database.open();
  try {
    final service = AnalyticsExportService(database.holder);
    final result = await service.exportForDate(exportDate: exportDate);
    stdout.writeln(
      'Analytics export ${result.exportDate}: '
      '${result.jobsRowCount} jobs rows, '
      '${result.objectKeys.length} objects',
    );
    for (final key in result.objectKeys) {
      stdout.writeln('  s3://${Env.s3AnalyticsBucket}/$key');
    }
  } finally {
    await database.close();
  }
}

String? _readArgValue(List<String> args, String flag) {
  final index = args.indexOf(flag);
  if (index == -1 || index + 1 >= args.length) {
    return null;
  }
  return args[index + 1];
}
