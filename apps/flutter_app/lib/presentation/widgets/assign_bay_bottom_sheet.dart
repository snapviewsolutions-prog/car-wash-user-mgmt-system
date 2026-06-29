import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../domain/entities/job.dart';
import '../screens/bays/bay_overview_screen.dart';
import '../screens/jobs/job_queue_screen.dart';

Future<void> showAssignBayBottomSheet(
  BuildContext context, {
  required WidgetRef ref,
  required String bayId,
  required String bayLabel,
  required String centerId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => _AssignBaySheet(
      bayId: bayId,
      bayLabel: bayLabel,
      centerId: centerId,
    ),
  );
}

class _AssignBaySheet extends ConsumerStatefulWidget {
  const _AssignBaySheet({
    required this.bayId,
    required this.bayLabel,
    required this.centerId,
  });

  final String bayId;
  final String bayLabel;
  final String centerId;

  @override
  ConsumerState<_AssignBaySheet> createState() => _AssignBaySheetState();
}

class _AssignBaySheetState extends ConsumerState<_AssignBaySheet> {
  String? _assigningJobId;

  List<Job> _queuedJobs(List<Job> jobs) {
    return jobs
        .where(
          (job) =>
              job.centerId == widget.centerId &&
              job.isWaitingInQueue &&
              job.bayId == null,
        )
        .toList()
      ..sort((a, b) {
        final aPos = a.queuePosition ?? 9999;
        final bPos = b.queuePosition ?? 9999;
        return aPos.compareTo(bPos);
      });
  }

  Future<void> _assignJob(Job job) async {
    setState(() => _assigningJobId = job.jobId);

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      await dataStore.patchJob(job.jobId, bayId: widget.bayId);
      ref.invalidate(bayJobsProvider);
      ref.invalidate(liveQueueProvider);
      ref.invalidate(jobListProvider);
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${job.displayPlate} assigned to ${widget.bayLabel}',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _assigningJobId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final jobsAsync = ref.watch(bayJobsProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      minChildSize: 0.35,
      maxChildSize: 0.85,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colorScheme.outline,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Assign to ${widget.bayLabel}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Select a queued vehicle',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: jobsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(child: Text('Failed to load: $error')),
                data: (jobs) {
                  final queued = _queuedJobs(jobs);
                  if (queued.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No unassigned vehicles in queue.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: queued.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final job = queued[index];
                      final busy = _assigningJobId == job.jobId;
                      return Card(
                        child: ListTile(
                          title: Text(job.displayPlate),
                          subtitle: Text(
                            [
                              if (job.vehicleSubtitle != null) job.vehicleSubtitle,
                              job.jobType ?? 'Wash',
                            ].whereType<String>().join(' • '),
                          ),
                          trailing: busy
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.chevron_right),
                          onTap: busy ? null : () => _assignJob(job),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
