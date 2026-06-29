import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../domain/entities/job.dart';
import '../../widgets/add_vehicle_job_sheet.dart';
import '../../widgets/cancel_wash_dialog.dart';
import '../../widgets/job_post_completion_actions.dart';
import '../../widgets/queue_job_card.dart';
import 'all_jobs_tab.dart';
import 'job_detail_screen.dart';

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

  Future<void> _completeWash(Job job) async {
    try {
      await markJobWashCompleted(ref, job);
      ref.invalidate(jobDetailProvider(job.jobId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Wash marked complete. Send WhatsApp or collect payment.')),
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

  Future<void> _startQueuedJob(Job job) async {
    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final updated = await dataStore.patchJob(job.jobId, status: 'InProgress');
      await notifyCustomerWashStartedIfNeeded(
        ref,
        job: updated,
        context: mounted ? context : null,
      );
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

  void _insertAfter(Job job) {
    context.push(
      '/jobs/create?insertAfter=${Uri.encodeComponent(job.jobId)}',
    );
  }

  void _addService(WidgetRef ref, Job job) {
    showAddVehicleJobSheet(context, ref: ref, anchorJob: job);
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
                onComplete: _completeWash,
                onCancel: _cancelJob,
                onCapture: _openCapture,
                onInsertAfter: _insertAfter,
                onAddService: _addService,
              ),
              const AllJobsTab(),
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
    required this.onComplete,
    required this.onCancel,
    required this.onCapture,
    required this.onInsertAfter,
    required this.onAddService,
  });

  final Future<void> Function() onRefresh;
  final Future<void> Function(Job job) onStart;
  final Future<void> Function(Job job) onComplete;
  final Future<void> Function(Job job) onCancel;
  final void Function(Job job) onCapture;
  final void Function(Job job) onInsertAfter;
  final void Function(WidgetRef ref, Job job) onAddService;

  @override
  ConsumerState<_LiveQueueTab> createState() => _LiveQueueTabState();
}

class _LiveQueueTabState extends ConsumerState<_LiveQueueTab>
    with AutomaticKeepAliveClientMixin {
  final _lastKnownStatuses = <String, String>{};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scheduleRefresh();
  }

  Future<void> _notifyAutoDispatchedJobs(List<Job> jobs) async {
    final seedOnly = _lastKnownStatuses.isEmpty;

    for (final job in jobs) {
      final previousStatus = _lastKnownStatuses[job.jobId];
      _lastKnownStatuses[job.jobId] = job.status;

      if (seedOnly) {
        continue;
      }

      final wasWaiting =
          previousStatus == 'Queued' || previousStatus == 'Pending';
      if (job.isInProgress && wasWaiting) {
        await notifyCustomerWashStartedIfNeeded(
          ref,
          job: job,
          context: mounted ? context : null,
        );
      }
    }

    final activeIds = jobs.map((job) => job.jobId).toSet();
    _lastKnownStatuses.removeWhere((jobId, _) => !activeIds.contains(jobId));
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

    ref.listen(liveQueueProvider, (previous, next) {
      next.whenData(_notifyAutoDispatchedJobs);
    });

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
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    QueueJobCard(
                      job: job,
                      onTap: () => context.push('/jobs/${Uri.encodeComponent(job.jobId)}'),
                      onStart: job.isWaitingInQueue ? () => widget.onStart(job) : null,
                      onComplete: job.isInProgress ? () => widget.onComplete(job) : null,
                      onCancel: () => widget.onCancel(job),
                      onCapture: () => widget.onCapture(job),
                      onAddService: job.isActive && !job.isAwaitingPayment
                          ? () => widget.onAddService(ref, job)
                          : null,
                      bottomActions: job.isAwaitingPayment
                          ? JobPostCompletionActions(job: job, ref: ref)
                          : null,
                    ),
                    if (job.isWaitingInQueue)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 4),
                        child: TextButton.icon(
                          onPressed: () => widget.onInsertAfter(job),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Insert vehicle here'),
                        ),
                      ),
                  ],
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
