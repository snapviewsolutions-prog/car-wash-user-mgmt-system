import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/di/providers.dart';
import '../../../core/di/session_controller.dart';
import '../../../core/utils/api_cache_service.dart';
import '../../../core/utils/inr_currency_format.dart';
import '../../../domain/entities/analytics.dart';
import '../../../domain/entities/bootstrap.dart';
import '../../../domain/entities/job_types.dart';
import '../../../domain/entities/user.dart';
import '../../../domain/entities/vehicle_types.dart';

import 'daily_summary_tab.dart';

final analyticsStatusProvider = FutureProvider.autoDispose<AnalyticsStatus>((ref) async {
  final analytics = ref.watch(analyticsAdapterProvider);
  return analytics.getStatus();
});

class AnalyticsFilters {
  AnalyticsFilters({
    required this.dateFrom,
    required this.dateTo,
    this.centerIds = const [],
    this.bayIds = const [],
    this.vehicleTypes = const [],
    this.jobTypes = const [],
    this.compareWith,
  });

  final DateTime dateFrom;
  final DateTime dateTo;
  final List<String> centerIds;
  final List<String> bayIds;
  final List<String> vehicleTypes;
  final List<String> jobTypes;
  final String? compareWith;

  AnalyticsQueryRequest toRequest() => AnalyticsQueryRequest(
    dateFrom: dateFrom,
    dateTo: dateTo,
    centerIds: centerIds,
    bayIds: bayIds,
    vehicleTypes: vehicleTypes,
    jobTypes: jobTypes,
    compareWith: compareWith,
  );
}

class AnalyticsFiltersNotifier extends Notifier<AnalyticsFilters> {
  @override
  AnalyticsFilters build() {
    final now = DateTime.now().toUtc();
    final start = DateTime.utc(now.year, now.month, now.day).subtract(const Duration(days: 6));
    final end = DateTime.utc(now.year, now.month, now.day).add(const Duration(days: 1));
    return AnalyticsFilters(dateFrom: start, dateTo: end, compareWith: 'previous_period');
  }

  void update(AnalyticsFilters filters) {
    state = filters;
  }
}

final analyticsFiltersProvider =
    NotifierProvider<AnalyticsFiltersNotifier, AnalyticsFilters>(
  AnalyticsFiltersNotifier.new,
);

final analyticsDashboardProvider =
    FutureProvider.autoDispose<AnalyticsDashboard>((ref) async {
  final status = await ref.watch(analyticsStatusProvider.future);
  if (!status.ready) {
    throw StateError('Analytics not ready');
  }
  final filters = ref.watch(analyticsFiltersProvider);
  final analytics = ref.watch(analyticsAdapterProvider);
  return analytics.query(filters.toRequest());
});

class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  Timer? _statusPollTimer;

  @override
  void dispose() {
    _statusPollTimer?.cancel();
    super.dispose();
  }

  void _scheduleStatusPoll(AnalyticsStatus status) {
    _statusPollTimer?.cancel();
    if (status.ready) return;
    _statusPollTimer = Timer(const Duration(minutes: 2), () async {
      if (!mounted) return;
      await ApiCacheService.instance.remove(
        ApiCacheService.instance.keyFor('analytics-status', const {}),
      );
      ref.invalidate(analyticsStatusProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(analyticsStatusProvider, (previous, next) {
      next.whenData(_scheduleStatusPoll);
    });

    final statusAsync = ref.watch(analyticsStatusProvider);

    return statusAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _UnavailablePanel(
        title: 'Analytics unavailable',
        message: 'Could not reach analytics status: $error',
      ),
      data: (status) {
        _scheduleStatusPoll(status);
        if (!status.summaryReady) {
          return const _UnavailablePanel(
            title: 'Analytics not available',
            message:
                'You do not have permission to view analytics. '
                'Contact your owner if you need access.',
          );
        }
        return _AnalyticsDashboard(
          key: ValueKey(
            'analytics-tabs-${status.ready}-'
            '${status.capabilities.operations}-'
            '${status.capabilities.financial}',
          ),
          status: status,
        );
      },
    );
  }
}

class _UnavailablePanel extends StatelessWidget {
  const _UnavailablePanel({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 48, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _AthenaPendingBanner extends StatelessWidget {
  const _AthenaPendingBanner({this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(
              Icons.info_outline,
              size: 18,
              color: Theme.of(context).colorScheme.onSecondaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Operations and Finance charts unlock after the first nightly '
                'Athena export (11 PM IST). Summary sheets work from live data.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: onRetry,
                child: const Text('Check again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AnalyticsDashboard extends ConsumerStatefulWidget {
  const _AnalyticsDashboard({required this.status, super.key});

  final AnalyticsStatus status;

  @override
  ConsumerState<_AnalyticsDashboard> createState() => _AnalyticsDashboardState();
}

class _AnalyticsDashboardState extends ConsumerState<_AnalyticsDashboard>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabCount, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  int get _tabCount {
    var count = 0;
    if (widget.status.capabilities.summary) count++;
    if (widget.status.ready && widget.status.capabilities.operations) count++;
    if (widget.status.ready && widget.status.capabilities.financial) count++;
    return count;
  }

  List<String> get _tabLabels {
    final labels = <String>[];
    if (widget.status.capabilities.summary) labels.add('Summary');
    if (widget.status.ready && widget.status.capabilities.operations) {
      labels.add('Operations');
    }
    if (widget.status.ready && widget.status.capabilities.financial) {
      labels.add('Finance');
    }
    return labels;
  }

  @override
  Widget build(BuildContext context) {
    final tabViews = <Widget>[
      if (widget.status.capabilities.summary)
        DailySummaryTab(status: widget.status),
      if (widget.status.ready && widget.status.capabilities.operations)
        _OperationsDashboard(status: widget.status),
      if (widget.status.ready && widget.status.capabilities.financial)
        _FinanceDashboard(status: widget.status),
    ];

    if (tabViews.length == 1 && !widget.status.ready) {
      return Column(
        children: [
          _AthenaPendingBanner(
            onRetry: () async {
              await ApiCacheService.instance.remove(
                ApiCacheService.instance.keyFor('analytics-status', const {}),
              );
              ref.invalidate(analyticsStatusProvider);
            },
          ),
          Expanded(child: tabViews.first),
        ],
      );
    }

    return Column(
      children: [
        Material(
          elevation: 1,
          child: TabBar(
            controller: _tabController,
            tabs: [for (final label in _tabLabels) Tab(text: label)],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: tabViews,
          ),
        ),
      ],
    );
  }
}

class _OperationsDashboard extends ConsumerWidget {
  const _OperationsDashboard({required this.status});

  final AnalyticsStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboardAsync = ref.watch(analyticsDashboardProvider);
    final bootstrap = ref.watch(sessionControllerProvider).bootstrap;
    final user = ref.watch(currentUserProvider);
    final filters = ref.watch(analyticsFiltersProvider);
    final centerNames = <String, String>{
      for (final c in bootstrap?.centers ?? const []) c.centerId: c.name,
    };

    return Column(
      children: [
        _FilterBar(
          bootstrap: bootstrap,
          user: user,
          filters: filters,
          onChanged: (next) =>
              ref.read(analyticsFiltersProvider.notifier).update(next),
          onApply: () => ref.invalidate(analyticsDashboardProvider),
        ),
        Expanded(
          child: dashboardAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('Failed to load analytics: $error')),
            data: (dashboard) => RefreshIndicator(
              onRefresh: () async => ref.invalidate(analyticsDashboardProvider),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _CardsSection(
                    dashboard: dashboard,
                    showFinancial: false,
                    showOperations: true,
                  ),
                  const SizedBox(height: 24),
                  _PieSection(
                    title: dashboard.singleCenterScope
                        ? 'Bay utilization'
                        : 'Bay utilization by outlet',
                    slices: dashboard.utilizationSlices,
                    centerNames: centerNames,
                    valueLabel: (s) =>
                        '${((s.utilization ?? 0) * 100).toStringAsFixed(0)}%',
                    emptyMessage: dashboard.singleCenterScope
                        ? 'No bay utilization data for the selected filters.'
                        : 'Select multiple outlets to compare utilization, or view bay breakdown at a single centre.',
                  ),
                  const SizedBox(height: 16),
                  _BarChartSection(
                    title: 'Peak hour distribution',
                    labels: List.generate(
                      24,
                      (h) => dashboard.peakHourDistribution
                          .where((e) => e.hour == h)
                          .map((e) => e.washCount)
                          .fold(0, (a, b) => a + b),
                    ),
                    xLabels: const [
                      '0', '', '', '', '', '', '6', '', '', '', '', '', '12',
                      '', '', '', '', '', '18', '', '', '', '', '23',
                    ],
                  ),
                  const SizedBox(height: 16),
                  _BarChartSection(
                    title: 'Washes by weekday',
                    labels: _weekdayCounts(dashboard.weekdayDistribution),
                    xLabels: const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<double> _weekdayCounts(List<WeekdayCount> data) {
    final counts = List<double>.filled(7, 0);
    for (final item in data) {
      if (item.weekdayIndex >= 0 && item.weekdayIndex < 7) {
        counts[item.weekdayIndex] = item.washCount.toDouble();
      }
    }
    return counts;
  }
}

class _FinanceDashboard extends ConsumerWidget {
  const _FinanceDashboard({required this.status});

  final AnalyticsStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboardAsync = ref.watch(analyticsDashboardProvider);
    final bootstrap = ref.watch(sessionControllerProvider).bootstrap;
    final user = ref.watch(currentUserProvider);
    final filters = ref.watch(analyticsFiltersProvider);
    final centerNames = <String, String>{
      for (final c in bootstrap?.centers ?? const []) c.centerId: c.name,
    };

    return Column(
      children: [
        _FilterBar(
          bootstrap: bootstrap,
          user: user,
          filters: filters,
          onChanged: (next) =>
              ref.read(analyticsFiltersProvider.notifier).update(next),
          onApply: () => ref.invalidate(analyticsDashboardProvider),
        ),
        Expanded(
          child: dashboardAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('Failed to load analytics: $error')),
            data: (dashboard) => RefreshIndicator(
              onRefresh: () async => ref.invalidate(analyticsDashboardProvider),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _CardsSection(
                    dashboard: dashboard,
                    showFinancial: true,
                    showOperations: false,
                  ),
                  const SizedBox(height: 24),
                  _PieSection(
                    title: 'Revenue by vehicle type',
                    slices: dashboard.revenueByVehicleType,
                    valueLabel: (s) => formatInr(s.revenue ?? 0),
                  ),
                  const SizedBox(height: 16),
                  _PieSection(
                    title: 'Revenue by job type',
                    slices: dashboard.revenueByJobType,
                    valueLabel: (s) => formatInr(s.revenue ?? 0),
                  ),
                  const SizedBox(height: 16),
                  _RevenueTrendChart(points: dashboard.revenueTrend),
                  const SizedBox(height: 16),
                  _OutletTable(
                    rows: dashboard.outletTable,
                    centerNames: centerNames,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.bootstrap,
    required this.user,
    required this.filters,
    required this.onChanged,
    required this.onApply,
  });

  final Bootstrap? bootstrap;
  final User? user;
  final AnalyticsFilters filters;
  final ValueChanged<AnalyticsFilters> onChanged;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final centers = bootstrap?.centers ?? [];
    final isOwner = user?.role == UserRole.owner;

    return Material(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final range = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 1)),
                      initialDateRange: DateTimeRange(
                        start: filters.dateFrom.toLocal(),
                        end: filters.dateTo.toLocal().subtract(const Duration(days: 1)),
                      ),
                    );
                    if (range != null) {
                      onChanged(
                        AnalyticsFilters(
                          dateFrom: DateTime.utc(
                            range.start.year,
                            range.start.month,
                            range.start.day,
                          ),
                          dateTo: DateTime.utc(
                            range.end.year,
                            range.end.month,
                            range.end.day,
                          ).add(const Duration(days: 1)),
                          centerIds: filters.centerIds,
                          bayIds: filters.bayIds,
                          vehicleTypes: filters.vehicleTypes,
                          jobTypes: filters.jobTypes,
                          compareWith: filters.compareWith,
                        ),
                      );
                      onApply();
                    }
                  },
                  icon: const Icon(Icons.date_range),
                  label: Text(
                    '${DateFormat.yMMMd().format(filters.dateFrom.toLocal())} – '
                    '${DateFormat.yMMMd().format(filters.dateTo.toLocal().subtract(const Duration(days: 1)))}',
                  ),
                ),
                DropdownMenu<String?>(
                  label: const Text('Compare'),
                  initialSelection: filters.compareWith,
                  dropdownMenuEntries: const [
                    DropdownMenuEntry(value: null, label: 'No comparison'),
                    DropdownMenuEntry(value: 'previous_period', label: 'Previous period'),
                    DropdownMenuEntry(value: 'year_ago', label: 'Same period last year'),
                  ],
                  onSelected: (value) {
                    onChanged(
                      AnalyticsFilters(
                        dateFrom: filters.dateFrom,
                        dateTo: filters.dateTo,
                        centerIds: filters.centerIds,
                        bayIds: filters.bayIds,
                        vehicleTypes: filters.vehicleTypes,
                        jobTypes: filters.jobTypes,
                        compareWith: value,
                      ),
                    );
                    onApply();
                  },
                ),
                if (isOwner && centers.length > 1)
                  FilterChip(
                    label: Text(
                      filters.centerIds.isEmpty
                          ? 'All outlets'
                          : '${filters.centerIds.length} outlet(s)',
                    ),
                    onSelected: (_) async {
                      final selected = await showDialog<List<String>>(
                        context: context,
                        builder: (context) => _MultiSelectDialog(
                          title: 'Outlets',
                          options: {
                            for (final c in centers) c.centerId: c.name,
                          },
                          selected: filters.centerIds,
                        ),
                      );
                      if (selected != null) {
                        onChanged(
                          AnalyticsFilters(
                            dateFrom: filters.dateFrom,
                            dateTo: filters.dateTo,
                            centerIds: selected,
                            bayIds: filters.bayIds,
                            vehicleTypes: filters.vehicleTypes,
                            jobTypes: filters.jobTypes,
                            compareWith: filters.compareWith,
                          ),
                        );
                        onApply();
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final type in VehicleTypes.dropdownOptions)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(type),
                        selected: filters.vehicleTypes.contains(type),
                        onSelected: (selected) {
                          final next = List<String>.from(filters.vehicleTypes);
                          if (selected) {
                            next.add(type);
                          } else {
                            next.remove(type);
                          }
                          onChanged(
                            AnalyticsFilters(
                              dateFrom: filters.dateFrom,
                              dateTo: filters.dateTo,
                              centerIds: filters.centerIds,
                              bayIds: filters.bayIds,
                              vehicleTypes: next,
                              jobTypes: filters.jobTypes,
                              compareWith: filters.compareWith,
                            ),
                          );
                          onApply();
                        },
                      ),
                    ),
                  for (final type in JobTypes.all)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(type),
                        selected: filters.jobTypes.contains(type),
                        onSelected: (selected) {
                          final next = List<String>.from(filters.jobTypes);
                          if (selected) {
                            next.add(type);
                          } else {
                            next.remove(type);
                          }
                          onChanged(
                            AnalyticsFilters(
                              dateFrom: filters.dateFrom,
                              dateTo: filters.dateTo,
                              centerIds: filters.centerIds,
                              bayIds: filters.bayIds,
                              vehicleTypes: filters.vehicleTypes,
                              jobTypes: next,
                              compareWith: filters.compareWith,
                            ),
                          );
                          onApply();
                        },
                      ),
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

class _MultiSelectDialog extends StatefulWidget {
  const _MultiSelectDialog({
    required this.title,
    required this.options,
    required this.selected,
  });

  final String title;
  final Map<String, String> options;
  final List<String> selected;

  @override
  State<_MultiSelectDialog> createState() => _MultiSelectDialogState();
}

class _MultiSelectDialogState extends State<_MultiSelectDialog> {
  late final Set<String> _selected = widget.selected.toSet();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final entry in widget.options.entries)
              CheckboxListTile(
                title: Text(entry.value),
                value: _selected.contains(entry.key),
                onChanged: (checked) {
                  setState(() {
                    if (checked == true) {
                      _selected.add(entry.key);
                    } else {
                      _selected.remove(entry.key);
                    }
                  });
                },
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(context, _selected.toList()),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

class _CardsSection extends StatelessWidget {
  const _CardsSection({
    required this.dashboard,
    required this.showFinancial,
    required this.showOperations,
  });

  final AnalyticsDashboard dashboard;
  final bool showFinancial;
  final bool showOperations;

  @override
  Widget build(BuildContext context) {
    final card = dashboard.currentCard;
    final comparison = dashboard.comparisonCard;
    final tiles = <Widget>[];
    if (showFinancial) {
      tiles.add(
        _MetricCard(
          title: 'Total revenue',
          value: formatInr(card.revenue ?? 0),
          delta: comparison?.revenueDelta,
        ),
      );
    }
    if (showOperations) {
      tiles.add(
        _MetricCard(
          title: 'Total washes',
          value: '${card.washCount ?? 0}',
          delta: comparison?.washCountDelta,
        ),
      );
      tiles.add(
        _MetricCard(
          title: 'Bay utilization',
          value: '${((card.bayUtilization ?? 0) * 100).toStringAsFixed(0)}%',
          delta: comparison?.bayUtilizationDelta,
        ),
      );
      tiles.add(
        _MetricCard(
          title: 'Avg queue wait',
          value: '${(card.avgQueueWaitMinutes ?? 0).toStringAsFixed(0)} min',
          delta: comparison?.avgQueueWaitMinutesDelta,
        ),
      );
      tiles.add(
        _MetricCard(
          title: 'Repeat patron rate',
          value: '${(card.repeatPatronRate ?? 0).toStringAsFixed(1)}%',
          delta: comparison?.repeatPatronRateDelta,
        ),
      );
    }
    if (showFinancial) {
      tiles.add(
        _MetricCard(
          title: 'Avg revenue / wash',
          value: formatInr(card.avgRevenuePerWash ?? 0),
        ),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.6,
      ),
      itemCount: tiles.length,
      itemBuilder: (context, index) => tiles[index],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    this.delta,
  });

  final String title;
  final String value;
  final num? delta;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.labelMedium),
            const Spacer(),
            Text(value, style: Theme.of(context).textTheme.titleLarge),
            if (delta != null) ...[
              const SizedBox(height: 4),
              Text(
                '${delta! >= 0 ? '+' : ''}${delta!.toStringAsFixed(1)}%',
                style: TextStyle(
                  color: delta! >= 0 ? colorScheme.primary : colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PieSection extends StatelessWidget {
  const _PieSection({
    required this.title,
    required this.slices,
    required this.valueLabel,
    this.emptyMessage,
    this.centerNames = const {},
  });

  final String title;
  final List<AnalyticsSlice> slices;
  final String Function(AnalyticsSlice slice) valueLabel;
  final String? emptyMessage;
  final Map<String, String> centerNames;

  String _sliceLabel(AnalyticsSlice slice) {
    final id = slice.id;
    if (id != null) {
      final mapped = centerNames[id];
      if (mapped != null && mapped.isNotEmpty) {
        return mapped;
      }
    }
    if (id != null && slice.label == id) {
      return centerNames[id] ?? slice.label;
    }
    return slice.label;
  }

  @override
  Widget build(BuildContext context) {
    if (slices.isEmpty) {
      return Card(
        child: ListTile(
          title: Text(title),
          subtitle: Text(emptyMessage ?? 'No data for selected filters.'),
        ),
      );
    }

    final colors = [
      Theme.of(context).colorScheme.primary,
      Theme.of(context).colorScheme.secondary,
      Theme.of(context).colorScheme.tertiary,
      Colors.orange,
      Colors.teal,
      Colors.purple,
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            SizedBox(
              height: 180,
              child: Row(
                children: [
                  Expanded(
                    child: PieChart(
                      PieChartData(
                        sections: [
                          for (var i = 0; i < slices.length; i++)
                            PieChartSectionData(
                              value: slices[i].percentage.toDouble().clamp(0.01, 100),
                              color: colors[i % colors.length],
                              title: '${slices[i].percentage.toStringAsFixed(0)}%',
                              radius: 56,
                              titleStyle: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < slices.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  color: colors[i % colors.length],
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text(_sliceLabel(slices[i]))),
                                Text(valueLabel(slices[i])),
                              ],
                            ),
                          ),
                      ],
                    ),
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

class _RevenueTrendChart extends StatelessWidget {
  const _RevenueTrendChart({required this.points});

  final List<RevenueTrendPoint> points;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return const Card(
        child: ListTile(
          title: Text('Revenue trend (6 months)'),
          subtitle: Text('No revenue data available.'),
        ),
      );
    }

    final maxY = points.fold<double>(
      0,
      (max, point) => point.revenue > max ? point.revenue.toDouble() : max,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Revenue trend (6 months)', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            SizedBox(
              height: 220,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  maxY: maxY <= 0 ? 1 : maxY * 1.1,
                  titlesData: FlTitlesData(
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        interval: 1,
                        getTitlesWidget: (value, meta) {
                          final index = value.toInt();
                          if (index < 0 || index >= points.length) {
                            return const SizedBox.shrink();
                          }
                          if (!points[index].showMonthLabel) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              DateFormat.MMM().format(points[index].weekStart.toLocal()),
                              style: const TextStyle(fontSize: 10),
                            ),
                          );
                        },
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 56,
                        getTitlesWidget: (value, meta) {
                          if (value == meta.max || value == meta.min) {
                            return const SizedBox.shrink();
                          }
                          return Text(
                            formatInr(value),
                            style: const TextStyle(fontSize: 10),
                          );
                        },
                      ),
                    ),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [
                        for (var i = 0; i < points.length; i++)
                          FlSpot(i.toDouble(), points[i].revenue.toDouble()),
                      ],
                      isCurved: true,
                      dotData: const FlDotData(show: false),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutletTable extends StatelessWidget {
  const _OutletTable({
    required this.rows,
    this.centerNames = const {},
  });

  final List<OutletRow> rows;
  final Map<String, String> centerNames;

  String _outletLabel(OutletRow row) {
    final mapped = centerNames[row.centerId];
    if (mapped != null && mapped.isNotEmpty) {
      return mapped;
    }
    if (row.name != row.centerId) {
      return row.name;
    }
    return row.centerId;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text('Revenue by outlet', style: Theme.of(context).textTheme.titleMedium),
            ),
            if (rows.isEmpty)
              const ListTile(subtitle: Text('No outlet revenue for selected filters.'))
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Outlet')),
                    DataColumn(label: Text('Revenue')),
                    DataColumn(label: Text('Washes')),
                    DataColumn(label: Text('Bay util')),
                  ],
                  rows: [
                    for (final row in rows)
                      DataRow(
                        cells: [
                          DataCell(Text(_outletLabel(row))),
                          DataCell(Text(formatInr(row.revenue))),
                          DataCell(Text('${row.washCount}')),
                          DataCell(
                            Text(
                              row.bayUtilization == null
                                  ? '—'
                                  : '${(row.bayUtilization! * 100).toStringAsFixed(0)}%',
                            ),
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

class _BarChartSection extends StatelessWidget {
  const _BarChartSection({
    required this.title,
    required this.labels,
    required this.xLabels,
  });

  final String title;
  final List<double> labels;
  final List<String> xLabels;

  @override
  Widget build(BuildContext context) {
    final maxY = labels.fold<double>(0, (max, v) => v > max ? v : max);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            SizedBox(
              height: 200,
              child: BarChart(
                BarChartData(
                  maxY: maxY <= 0 ? 1 : maxY * 1.2,
                  titlesData: FlTitlesData(
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, meta) {
                          final index = value.toInt();
                          if (index < 0 || index >= xLabels.length || xLabels[index].isEmpty) {
                            return const SizedBox.shrink();
                          }
                          return Text(xLabels[index], style: const TextStyle(fontSize: 10));
                        },
                      ),
                    ),
                    leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true)),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                  barGroups: [
                    for (var i = 0; i < labels.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: labels[i],
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
