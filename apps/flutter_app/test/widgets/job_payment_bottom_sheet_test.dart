import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/presentation/widgets/job_payment_bottom_sheet.dart';

import '../fixtures/job_fixtures.dart';
import '../support/widget_harness.dart';

void main() {
  testWidgets('JobPaymentBottomSheet prefills editable amount from job prices',
      (tester) async {
    await tester.pumpWidget(
      pumpHarness(
        child: JobPaymentBottomSheet(
          job: testJob(price: 500, status: 'AwaitingPayment'),
          initialVehicleJobs: [
            testJob(price: 500, status: 'AwaitingPayment'),
          ],
          scrollController: ScrollController(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsWidgets);
    expect(find.text('₹ 500'), findsOneWidget);
    expect(find.text('Add service'), findsOneWidget);
  });

  testWidgets('JobPaymentBottomSheet confirms cash payment', (tester) async {
    JobPaymentResult? result;
    await tester.pumpWidget(
      pumpHarness(
        child: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              result = await showModalBottomSheet<JobPaymentResult>(
                context: context,
                isScrollControlled: true,
                builder: (context) => SizedBox(
                  height: 640,
                  child: JobPaymentBottomSheet(
                    job: testJob(status: 'InProgress'),
                    initialVehicleJobs: [testJob(status: 'InProgress')],
                    scrollController: ScrollController(),
                  ),
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '750');
    await tester.tap(find.text('CONFIRM PAYMENT'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.amountPaid, 750);
    expect(result!.paymentMethod, 'Cash');
  });

  testWidgets('JobPaymentBottomSheet auto-fills split companion amount',
      (tester) async {
    await tester.pumpWidget(
      pumpHarness(
        child: JobPaymentBottomSheet(
          job: testJob(status: 'InProgress'),
          initialVehicleJobs: [testJob(status: 'InProgress')],
          scrollController: ScrollController(),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).first, '500');
    await tester.tap(find.text('Split'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(1), '200');
    await tester.pumpAndSettle();

    final upiField = tester.widget<TextField>(find.byType(TextField).at(2));
    expect(upiField.controller?.text, '300');
  });

  testWidgets('showJobPaymentBottomSheet opens payment flow', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: testTheme(),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: Consumer(
                    builder: (context, ref, _) {
                      return FilledButton(
                        onPressed: () async {
                          await showJobPaymentBottomSheet(
                            context,
                            ref: ref,
                            job: testJob(status: 'InProgress'),
                          );
                        },
                        child: const Text('Open'),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Complete Payment'), findsOneWidget);
    expect(find.text('Add service'), findsOneWidget);
  });
}
