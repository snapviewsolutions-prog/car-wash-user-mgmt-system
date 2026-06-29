import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../domain/entities/bay_state.dart';
import '../../../domain/entities/bootstrap.dart' as entities;
import '../../../domain/entities/job.dart';
import '../../widgets/assign_bay_bottom_sheet.dart';
import '../../widgets/bay_status_card.dart';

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
        final activeJobs = jobs.where((job) => job.isActive).toList();
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(bayJobsProvider),
          child: ListView(
            padding: const EdgeInsets.all(16),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Text(
                'Bay Overview',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              for (final center in bootstrapData?.centers ??
                  <entities.WashCenter>[]) ...[
                Text(
                  center.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.92,
                  ),
                  itemCount: center.bays.length,
                  itemBuilder: (context, index) {
                    final bay = center.bays[index];
                    final occupancy =
                        resolveBayOccupancy(bay.bayId, activeJobs);
                    return BayStatusCard(
                      bayLabel: bay.label,
                      occupancy: occupancy,
                      onTap: () => _onBayTap(
                        context,
                        ref,
                        bay: bay,
                        centerId: center.centerId,
                        occupancy: occupancy,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        );
      },
    );
  }

  void _onBayTap(
    BuildContext context,
    WidgetRef ref, {
    required entities.Bay bay,
    required String centerId,
    required BayOccupancy occupancy,
  }) {
    final job = occupancy.job;
    if (occupancy.state == BayState.vacant) {
      showAssignBayBottomSheet(
        context,
        ref: ref,
        bayId: bay.bayId,
        bayLabel: bay.label,
        centerId: centerId,
      );
      return;
    }
    if (job != null) {
      context.push('/jobs/${Uri.encodeComponent(job.jobId)}');
    }
  }
}
