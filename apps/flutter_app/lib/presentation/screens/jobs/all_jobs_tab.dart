import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/job_date_utils.dart';
import '../../../domain/entities/job.dart';
import '../../widgets/all_jobs_list_tile.dart';
import 'job_queue_screen.dart';

class AllJobsTab extends ConsumerStatefulWidget {
  const AllJobsTab({super.key});

  @override
  ConsumerState<AllJobsTab> createState() => _AllJobsTabState();
}

class _AllJobsTabState extends ConsumerState<AllJobsTab>
    with AutomaticKeepAliveClientMixin {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  JobHistoryFilter _filter = JobHistoryFilter.all;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Job> _filterJobs(List<Job> jobs) {
    return jobs
        .where((job) => jobMatchesFilter(job, _filter))
        .where((job) => jobMatchesSearch(job, _searchQuery))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final jobsAsync = ref.watch(jobListProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return jobsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _ScrollableMessage(
        onRefresh: () async => ref.invalidate(jobListProvider),
        message: 'Failed to load jobs: $error',
      ),
      data: (jobs) {
        final filtered = _filterJobs(jobs);
        if (jobs.isEmpty) {
          return _ScrollableMessage(
            onRefresh: () async => ref.invalidate(jobListProvider),
            message: 'No jobs yet. Tap New Job to create one.',
          );
        }

        final sections = groupJobsByDate(filtered);

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(jobListProvider),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: _AllJobsHeaderDelegate(
                  searchController: _searchController,
                  searchQuery: _searchQuery,
                  filter: _filter,
                  backgroundColor: colorScheme.surface,
                  onSearchChanged: (value) => setState(() => _searchQuery = value),
                  onFilterChanged: (filter) => setState(() => _filter = filter),
                ),
              ),
              if (filtered.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No jobs match your search or filter.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ),
                )
              else
                for (final section in sections) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Text(
                        section.header,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              letterSpacing: 1.2,
                            ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) =>
                            AllJobsListTile(job: section.jobs[index]),
                        childCount: section.jobs.length,
                      ),
                    ),
                  ),
                ],
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
          ),
        );
      },
    );
  }
}

class _AllJobsHeaderDelegate extends SliverPersistentHeaderDelegate {
  _AllJobsHeaderDelegate({
    required this.searchController,
    required this.searchQuery,
    required this.filter,
    required this.backgroundColor,
    required this.onSearchChanged,
    required this.onFilterChanged,
  });

  final TextEditingController searchController;
  final String searchQuery;
  final JobHistoryFilter filter;
  final Color backgroundColor;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<JobHistoryFilter> onFilterChanged;

  static final _filters = <(JobHistoryFilter, String)>[
    (JobHistoryFilter.all, 'All'),
    (JobHistoryFilter.inProgress, 'In Progress'),
    (JobHistoryFilter.completed, 'Completed'),
    (JobHistoryFilter.cancelled, 'Cancelled'),
  ];

  @override
  double get minExtent => 116;

  @override
  double get maxExtent => 116;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Material(
      color: backgroundColor,
      elevation: overlapsContent ? 2 : 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: searchController,
              decoration: InputDecoration(
                hintText: 'Search by plate or model...',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 20),
                        onPressed: () {
                          searchController.clear();
                          onSearchChanged('');
                        },
                      )
                    : null,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
              onChanged: onSearchChanged,
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _filters.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final (value, label) = _filters[index];
                  return FilterChip(
                    label: Text(label),
                    selected: filter == value,
                    onSelected: (_) => onFilterChanged(value),
                    visualDensity: VisualDensity.compact,
                    showCheckmark: false,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _AllJobsHeaderDelegate oldDelegate) {
    return oldDelegate.searchQuery != searchQuery ||
        oldDelegate.filter != filter ||
        oldDelegate.backgroundColor != backgroundColor;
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
