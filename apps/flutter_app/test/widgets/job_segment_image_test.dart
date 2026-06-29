import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/presentation/widgets/job_segment_image.dart';
import '../support/widget_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('uses the provided local path when rendering', (tester) async {
    final missingPath =
        '${Directory.systemTemp.path}/carwash_missing_${DateTime.now().microsecondsSinceEpoch}.png';

    await tester.pumpWidget(
      pumpHarness(
        child: JobSegmentImage(localPath: missingPath),
      ),
    );

    expect(find.byType(JobSegmentImage), findsOneWidget);
    expect(find.byIcon(Icons.broken_image), findsOneWidget);
  });
}
