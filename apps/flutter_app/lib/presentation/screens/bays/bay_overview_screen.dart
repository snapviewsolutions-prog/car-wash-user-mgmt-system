import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/providers.dart';
import '../../../domain/entities/bootstrap.dart' as entities;
import '../../../domain/entities/job.dart';

final bayJobsProvider = FutureProvider.autoDispose<List<Job>>((ref) async {
  final dataStore = ref.watch(dataStoreAdapterProvider);
  return dataStore.listJobs();
});

class BayOverviewScreen extends ConsumerWidget {
  const BayOverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrapData = ref.watch(bootstrapProvider).value;
    final jobsAsync = ref.watch(bayJobsProvider);

    return jobsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('Failed to load bays: $error')),
      data: (jobs) {
        final activeJobs = jobs
            .where((job) => job.status != 'Completed')
            .toList();
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(bayJobsProvider),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Bay overview', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              for (final center in bootstrapData?.centers ?? <entities.WashCenter>[]) ...[
                Text(center.name, style: Theme.of(context).textTheme.titleMedium),
                for (final bay in center.bays)
                  Card(
                    child: ListTile(
                      title: Text(bay.label),
                      subtitle: Text(
                        _baySubtitle(bay.bayId, activeJobs),
                      ),
                      leading: Icon(
                        _bayInUse(bay.bayId, activeJobs)
                            ? Icons.local_car_wash
                            : Icons.garage_outlined,
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );
      },
    );
  }

  bool _bayInUse(String bayId, List<Job> jobs) {
    return jobs.any((job) => job.bayId == bayId && job.isInProgress);
  }

  String _baySubtitle(String bayId, List<Job> jobs) {
    for (final job in jobs) {
      if (job.bayId == bayId && job.isInProgress) {
        return '${job.status} • ${job.vehicleId}';
      }
    }
    return 'Available';
  }
}
