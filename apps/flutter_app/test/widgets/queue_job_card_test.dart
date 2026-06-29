import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/presentation/widgets/job_status_badge.dart';
import 'package:flutter_app/presentation/widgets/queue_job_card.dart';

import '../fixtures/job_fixtures.dart';
import '../support/widget_harness.dart';

void main() {
  group('QueueJobCard', () {
    testWidgets('shows START WASH for queued jobs', (tester) async {
      var started = false;
      await tester.pumpWidget(
        pumpHarness(
          child: QueueJobCard(
            job: testJob(status: 'Queued', queuePosition: 1),
            onTap: () {},
            onCapture: () {},
            onCancel: () {},
            onStart: () => started = true,
          ),
        ),
      );

      expect(find.text('START WASH'), findsOneWidget);
      await tester.tap(find.text('START WASH'));
      await tester.pump();
      expect(started, isTrue);
    });

    testWidgets('shows COMPLETE for in-progress jobs', (tester) async {
      var opened = false;
      await tester.pumpWidget(
        pumpHarness(
          child: QueueJobCard(
            job: testJob(status: 'InProgress'),
            onTap: () => opened = true,
            onCapture: () {},
            onCancel: () {},
          ),
        ),
      );

      expect(find.text('COMPLETE'), findsOneWidget);
      await tester.tap(find.text('COMPLETE'));
      await tester.pump();
      expect(opened, isTrue);
    });

    testWidgets('exposes swipe actions for photos and cancel', (tester) async {
      var cancelled = false;
      await tester.pumpWidget(
        pumpHarness(
          child: QueueJobCard(
            job: testJob(status: 'Queued'),
            onTap: () {},
            onCapture: () {},
            onCancel: () => cancelled = true,
            onStart: () {},
          ),
        ),
      );

      await tester.drag(find.byType(QueueJobCard), const Offset(-300, 0));
      await tester.pumpAndSettle();

      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(cancelled, isTrue);
    });
  });

  group('primaryActionLabelFor', () {
    test('maps queue and in-progress statuses', () {
      expect(
        QueueJobCard.primaryActionLabelFor(testJob(status: 'Queued')),
        'START WASH',
      );
      expect(
        QueueJobCard.primaryActionLabelFor(testJob(status: 'InProgress')),
        'COMPLETE',
      );
    });
  });

  group('JobStatusBadge', () {
    testWidgets('renders completed label', (tester) async {
      await tester.pumpWidget(
        pumpHarness(child: const JobStatusBadge(status: 'Completed')),
      );
      expect(find.text('Completed'), findsOneWidget);
    });
  });
}
