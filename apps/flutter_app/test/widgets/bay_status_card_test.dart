import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/domain/entities/bay_state.dart';
import 'package:flutter_app/presentation/widgets/bay_status_card.dart';

import '../fixtures/job_fixtures.dart';
import '../support/widget_harness.dart';

void main() {
  testWidgets('BayStatusCard invokes onTap', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      pumpHarness(
        child: BayStatusCard(
          bayLabel: 'Bay 1',
          occupancy: const BayOccupancy(state: BayState.vacant),
          onTap: () => tapped = true,
        ),
      ),
    );

    expect(find.text('VACANT'), findsOneWidget);
    expect(find.text('Tap to assign'), findsOneWidget);

    await tester.tap(find.byType(BayStatusCard));
    await tester.pump();
    expect(tapped, isTrue);
  });

  testWidgets('BayStatusCard shows plate for active bay', (tester) async {
    final job = testJob(status: 'InProgress', bayId: 'bay-1');
    await tester.pumpWidget(
      pumpHarness(
        child: BayStatusCard(
          bayLabel: 'Bay 1',
          occupancy: BayOccupancy(state: BayState.active, job: job),
          onTap: () {},
        ),
      ),
    );

    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.textContaining('KA'), findsOneWidget);
  });
}
