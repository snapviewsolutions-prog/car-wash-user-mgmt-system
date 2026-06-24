import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/di/providers.dart';
import '../../../domain/entities/analytics.dart';

final analyticsBundleProvider = FutureProvider.autoDispose<AnalyticsBundle>((ref) async {
  final analytics = ref.watch(analyticsAdapterProvider);
  final summary = await analytics.getSummary(period: 'week');
  final utilization = await analytics.getBayUtilization(period: 'week');
  final performance = await analytics.getUserPerformance(period: 'week');
  return AnalyticsBundle(
    summary: summary,
    utilization: utilization,
    performance: performance,
  );
});

class AnalyticsBundle {
  const AnalyticsBundle({
    required this.summary,
    required this.utilization,
    required this.performance,
  });

  final AnalyticsSummary summary;
  final BayUtilization utilization;
  final UserPerformance performance;
}

class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final analyticsAsync = ref.watch(analyticsBundleProvider);
    final currency = NumberFormat.simpleCurrency();

    return analyticsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('Failed to load analytics: $error')),
      data: (bundle) => RefreshIndicator(
        onRefresh: () async => ref.invalidate(analyticsBundleProvider),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Summary (${bundle.summary.period})',
                style: Theme.of(context).textTheme.titleLarge),
            ListTile(
              title: const Text('Completed jobs'),
              trailing: Text('${bundle.summary.jobsCount}'),
            ),
            ListTile(
              title: const Text('Revenue'),
              trailing: Text(currency.format(bundle.summary.revenue)),
            ),
            const Divider(height: 32),
            Text('Bay utilization', style: Theme.of(context).textTheme.titleLarge),
            for (final bay in bundle.utilization.bays)
              ListTile(
                title: Text(bay.label),
                subtitle: Text(
                  '${bay.occupiedMinutes} / ${bay.availableMinutes} min',
                ),
                trailing: Text('${(bay.utilization * 100).toStringAsFixed(0)}%'),
              ),
            const Divider(height: 32),
            Text('User performance', style: Theme.of(context).textTheme.titleLarge),
            for (final user in bundle.performance.users)
              ListTile(
                title: Text(user.displayName),
                subtitle: Text('${user.jobsCompleted} jobs'),
                trailing: Text(currency.format(user.revenueHandled)),
              ),
          ],
        ),
      ),
    );
  }
}
