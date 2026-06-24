import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:flutter_app/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('bootstrap, login, and create job against live API', (tester) async {
    await app.bootstrapApp();
    await tester.pumpAndSettle(const Duration(seconds: 15));

    expect(find.text('Enterprise Setup'), findsOneWidget);
    await tester.tap(find.byKey(const Key('bootstrap_continue')));
    await tester.pumpAndSettle(const Duration(seconds: 15));

    // Router redirects needsLogin straight to /login (skips bootstrap result).
    expect(find.text('Sign In'), findsOneWidget);
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle(const Duration(seconds: 15));

    expect(find.byKey(const Key('jobs_create_fab')), findsOneWidget);
    await tester.tap(find.byKey(const Key('jobs_create_fab')));
    await tester.pumpAndSettle(const Duration(seconds: 5));

    final plate = 'IT-${DateTime.now().millisecondsSinceEpoch}';
    await tester.enterText(find.byType(TextField).first, plate);

    await tester.tap(find.text('Center'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Main Center').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('create_job_submit')));
    await tester.pumpAndSettle(const Duration(seconds: 15));

    expect(find.text('Job Detail'), findsOneWidget);
    expect(find.textContaining('Status:'), findsOneWidget);
  });
}
