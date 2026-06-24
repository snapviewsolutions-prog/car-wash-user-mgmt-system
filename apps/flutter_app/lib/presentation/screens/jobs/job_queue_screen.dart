import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../core/utils/delivery_time.dart';
import '../../../domain/entities/job.dart';
import '../../widgets/cancel_wash_dialog.dart';

final jobListProvider = FutureProvider.autoDispose<List<Job>>((ref) async {
  final dataStore = ref.watch(dataStoreAdapterProvider);
  return dataStore.listJobs();
});

final liveQueueProvider = FutureProvider.autoDispose<List<Job>>((ref) async {
  final bootstrap = await ref.watch(bootstrapProvider.future);
  final centerId = bootstrap?.centers.firstOrNull?.centerId;
  if (centerId == null) {
    return const [];
  }
  final dataStore = ref.watch(dataStoreAdapterProvider);
  return dataStore.listLiveQueue(centerId: centerId);
});

class JobQueueScreen extends ConsumerStatefulWidget {
  const JobQueueScreen({super.key});

  @override
  ConsumerState<JobQueueScreen> createState() => _JobQueueScreenState();
}

class _JobQueueScreenState extends ConsumerState<JobQueueScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.invalidate(liveQueueProvider);
      ref.invalidate(jobListProvider);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _refreshLiveQueue() async {
    ref.invalidate(liveQueueProvider);
    await ref.read(liveQueueProvider.future);
  }

  Future<void> _startQueuedJob(Job job) async {
    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      await dataStore.patchJob(job.jobId, status: 'InProgress');
      ref.invalidate(liveQueueProvider);
      ref.invalidate(jobListProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Wash started')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  Future<void> _cancelJob(Job job) async {
    final confirmed = await confirmCancelWash(
      context,
      plateLabel: job.displayPlate,
    );
    if (!confirmed || !mounted) {
      return;
    }

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      await dataStore.patchJob(job.jobId, status: 'Cancelled');
      ref.invalidate(liveQueueProvider);
      ref.invalidate(jobListProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Wash cancelled. No payment charged.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  void _openCapture(Job job) {
    context.push(
      '/jobs/${Uri.encodeComponent(job.jobId)}?capture=1',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Live Queue'),
            Tab(text: 'All Jobs'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _LiveQueueTab(
                onRefresh: _refreshLiveQueue,
                onStart: _startQueuedJob,
                onCancel: _cancelJob,
                onCapture: _openCapture,
              ),
              const _AllJobsTab(),
            ],
          ),
        ),
      ],
    );
  }
}

class _LiveQueueTab extends ConsumerStatefulWidget {
  const _LiveQueueTab({
    required this.onRefresh,
    required this.onStart,
    required this.onCancel,
    required this.onCapture,
  });

  final Future<void> Function() onRefresh;
  final Future<void> Function(Job job) onStart;
  final Future<void> Function(Job job) onCancel;
  final void Function(Job job) onCapture;

  @override
  ConsumerState<_LiveQueueTab> createState() => _LiveQueueTabState();
}

class _LiveQueueTabState extends ConsumerState<_LiveQueueTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    Future<void>.delayed(const Duration(seconds: 10), () {
      if (!mounted) {
        return;
      }
      ref.invalidate(liveQueueProvider);
      _scheduleRefresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final queueAsync = ref.watch(liveQueueProvider);

    return _TabBody(
      child: queueAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ScrollableMessage(
          onRefresh: widget.onRefresh,
          message: 'Failed to load queue: $error',
        ),
        data: (jobs) {
          if (jobs.isEmpty) {
            return _ScrollableMessage(
              onRefresh: widget.onRefresh,
              message: 'No vehicles in queue. Tap New Job to add one.',
            );
          }

          return RefreshIndicator(
            onRefresh: widget.onRefresh,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: jobs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final job = jobs[index];
                return _QueueJobCard(
                  job: job,
                  onTap: () => context.push('/jobs/${Uri.encodeComponent(job.jobId)}'),
                  onStart: job.isWaitingInQueue ? () => widget.onStart(job) : null,
                  onCancel: () => widget.onCancel(job),
                  onCapture: () => widget.onCapture(job),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _QueueJobCard extends StatelessWidget {
  const _QueueJobCard({
    required this.job,
    required this.onTap,
    required this.onCapture,
    required this.onCancel,
    this.onStart,
  });

  final Job job;
  final VoidCallback onTap;
  final VoidCallback onCapture;
  final VoidCallback onCancel;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final position = job.queuePosition;

    return Card(
      color: job.deadlineWarning
          ? Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.35)
          : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 20,
              child: Text(
                position?.toString() ?? '•',
                style: const TextStyle(fontSize: 13),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            job.displayPlate,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          if (job.vehicleSubtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(job.vehicleSubtitle!),
                          ],
                          const SizedBox(height: 4),
                          Text('${job.status} • ${job.jobType ?? 'Wash'}'),
                          Text(
                            deliveryLabel(job),
                            style: TextStyle(
                              color: job.isWaitingInQueue
                                  ? Colors.amber.shade700
                                  : Colors.blue.shade700,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (job.bayId != null) Text('Bay: ${job.bayId}'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: onCapture,
                        icon: const Icon(Icons.camera_alt_outlined, size: 18),
                        label: const Text('Photos'),
                      ),
                      if (onStart != null)
                        FilledButton(
                          onPressed: onStart,
                          child: const Text('Start'),
                        ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        ),
                        onPressed: onCancel,
                        child: const Text('Cancel'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AllJobsTab extends ConsumerStatefulWidget {
  const _AllJobsTab();

  @override
  ConsumerState<_AllJobsTab> createState() => _AllJobsTabState();
}

class _AllJobsTabState extends ConsumerState<_AllJobsTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final jobsAsync = ref.watch(jobListProvider);

    return _TabBody(
      child: jobsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ScrollableMessage(
          onRefresh: () async => ref.invalidate(jobListProvider),
          message: 'Failed to load jobs: $error',
        ),
        data: (jobs) {
          if (jobs.isEmpty) {
            return _ScrollableMessage(
              onRefresh: () async => ref.invalidate(jobListProvider),
              message: 'No jobs yet. Tap New Job to create one.',
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(jobListProvider),
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: jobs.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, index) {
                final job = jobs[index];
                return ListTile(
                  title: Text(job.displayPlate),
                  subtitle: Text('${job.status} • ${job.jobType ?? 'Wash'}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/jobs/${Uri.encodeComponent(job.jobId)}'),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _TabBody extends StatelessWidget {
  const _TabBody({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(child: child);
  }
}

class _ScrollableMessage extends StatelessWidget {
  const _ScrollableMessage({
    required this.onRefresh,
    required this.message,
  });

  final Future<void> Function() onRefresh;
  final String message;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              message,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
