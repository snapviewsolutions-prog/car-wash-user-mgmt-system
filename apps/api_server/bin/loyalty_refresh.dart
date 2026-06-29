import 'dart:io';

import 'package:api_server/config/env.dart';
import 'package:api_server/db/database.dart';
import 'package:api_server/patrons/loyalty_service.dart';

Future<void> main(List<String> args) async {
  Env.load();
  final database = await Database.open();

  try {
    final loyalty = LoyaltyService(database.holder);
    final enterpriseId = _enterpriseArg(args);
    await loyalty.refreshAll(enterpriseId: enterpriseId);
    stdout.writeln(
      enterpriseId == null
          ? 'Loyalty refresh complete for all enterprises.'
          : 'Loyalty refresh complete for enterprise $enterpriseId.',
    );
  } catch (error, stackTrace) {
    stderr.writeln('Loyalty refresh failed: $error');
    stderr.writeln(stackTrace);
    exitCode = 1;
  } finally {
    await database.close();
  }
}

String? _enterpriseArg(List<String> args) {
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--enterprise' && i + 1 < args.length) {
      return args[i + 1];
    }
  }
  return null;
}
