import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/di/providers.dart';
import '../../../core/di/session_controller.dart';
import '../../../core/utils/inr_currency_format.dart';
import '../../../domain/entities/bootstrap.dart';
import '../../../domain/entities/analytics.dart';
import '../../../domain/entities/user.dart';
import 'daily_summary_refresh.dart';

class DailySummaryFilters {
  const DailySummaryFilters({
    required this.date,
    this.centerId,
  });

  final DateTime date;
  final String? centerId;

  DailySummaryRequest toRequest({bool forceRefresh = false}) => DailySummaryRequest(
    date: date,
    centerId: centerId,
    forceRefresh: forceRefresh,
  );
}

class DailySummaryFiltersNotifier extends Notifier<DailySummaryFilters> {
  @override
  DailySummaryFilters build() {
    final local = DateTime.now();
    return DailySummaryFilters(
      date: DateTime.utc(local.year, local.month, local.day),
    );
  }

  void update(DailySummaryFilters filters) {
    state = filters;
  }
}

final dailySummaryFiltersProvider =
    NotifierProvider<DailySummaryFiltersNotifier, DailySummaryFilters>(
  DailySummaryFiltersNotifier.new,
);

class DailySummaryForceRefreshNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

final dailySummaryForceRefreshProvider =
    NotifierProvider<DailySummaryForceRefreshNotifier, bool>(
  DailySummaryForceRefreshNotifier.new,
);

String resolveOutletDisplayName(
  DailySummaryOutlet outlet,
  List<WashCenter> centers,
) {
  for (final center in centers) {
    if (center.centerId == outlet.centerId) {
      return center.name;
    }
  }
  if (outlet.name != outlet.centerId) {
    return outlet.name;
  }
  return outlet.centerId;
}

final dailySummaryProvider = FutureProvider.autoDispose<DailySummary>((ref) async {
  final filters = ref.watch(dailySummaryFiltersProvider);
  final forceRefresh = ref.watch(dailySummaryForceRefreshProvider);
  final analytics = ref.watch(analyticsAdapterProvider);
  return analytics.dailySummary(filters.toRequest(forceRefresh: forceRefresh));
});

class DailySummaryTab extends ConsumerStatefulWidget {
  const DailySummaryTab({
    required this.status,
    super.key,
  });

  final AnalyticsStatus status;

  @override
  ConsumerState<DailySummaryTab> createState() => _DailySummaryTabState();
}

class _DailySummaryTabState extends ConsumerState<DailySummaryTab> {
  Timer? _refreshTimer;
  DateTime? _lastUpdatedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleNextRefresh());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _scheduleNextRefresh() {
    _refreshTimer?.cancel();
    final filters = ref.read(dailySummaryFiltersProvider);
    if (!DailySummaryRefreshSchedule.isSelectedDateToday(filters.date)) {
      return;
    }

    final delay = DailySummaryRefreshSchedule.delayUntilNextRefresh();
    _refreshTimer = Timer(delay, _onScheduledRefresh);
  }

  Future<void> _onScheduledRefresh() async {
    if (!mounted) return;

    final filters = ref.read(dailySummaryFiltersProvider);
    if (DailySummaryRefreshSchedule.isSelectedDateToday(filters.date) &&
        DailySummaryRefreshSchedule.isWithinRefreshWindow()) {
      await _refreshSummary(forceRefresh: true);
    }
    _scheduleNextRefresh();
  }

  Future<void> _refreshSummary({bool forceRefresh = false}) async {
    if (forceRefresh) {
      ref.read(dailySummaryForceRefreshProvider.notifier).set(true);
    }
    ref.invalidate(dailySummaryProvider);
    if (forceRefresh && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(dailySummaryForceRefreshProvider.notifier).set(false);
        }
      });
    }
    if (mounted) {
      setState(() => _lastUpdatedAt = DateTime.now());
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(dailySummaryFiltersProvider, (previous, next) {
      if (previous?.date != next.date || previous?.centerId != next.centerId) {
        _scheduleNextRefresh();
      }
    });
    ref.listen(dailySummaryProvider, (previous, next) {
      next.whenData((summary) {
        if (mounted) {
          setState(() => _lastUpdatedAt = summary.asOf ?? DateTime.now());
        }
      });
    });

    final summaryAsync = ref.watch(dailySummaryProvider);

    final bootstrap = ref.watch(sessionControllerProvider).bootstrap;
    final user = ref.watch(currentUserProvider);
    final filters = ref.watch(dailySummaryFiltersProvider);
    final isToday = DailySummaryRefreshSchedule.isSelectedDateToday(filters.date);
    final autoRefreshActive =
        isToday && DailySummaryRefreshSchedule.isWithinRefreshWindow();

    return Column(
      children: [
        _DailySummaryFilterBar(
          bootstrap: bootstrap,
          user: user,
          filters: filters,
          lastUpdatedAt: _lastUpdatedAt,
          autoRefreshActive: autoRefreshActive,
          onChanged: (next) =>
              ref.read(dailySummaryFiltersProvider.notifier).update(next),
          onApply: () => _refreshSummary(forceRefresh: true),
        ),
        Expanded(
          child: summaryAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('Failed to load daily summary: $error')),
            data: (summary) {
              final settings = widget.status.analyticsSettings;
              final showFinancial = summary.includeFinancial ||
                  user?.role.canViewFinancialAnalytics(settings) == true;
              final showOperations = summary.includeOperations ||
                  user?.role.canViewOperationsAnalytics(settings) == true;
              final centers = bootstrap?.centers ?? const <WashCenter>[];

              return RefreshIndicator(
                onRefresh: () => _refreshSummary(forceRefresh: true),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final outlet in summary.outlets) ...[
                      if (summary.outlets.length > 1) ...[
                        Text(
                          resolveOutletDisplayName(outlet, centers),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                      ],
                      _OutletSummaryCards(
                        outlet: outlet,
                        showFinancial: showFinancial,
                        showOperations: showOperations,
                      ),
                      const SizedBox(height: 24),
                    ],
                    if (summary.outlets.isEmpty)
                      const Card(
                        child: ListTile(
                          title: Text('No data for this day'),
                          subtitle: Text(
                            'Completed jobs for the selected date and outlet will appear here.',
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DailySummaryFilterBar extends StatelessWidget {
  const _DailySummaryFilterBar({
    required this.bootstrap,
    required this.user,
    required this.filters,
    required this.lastUpdatedAt,
    required this.autoRefreshActive,
    required this.onChanged,
    required this.onApply,
  });

  final Bootstrap? bootstrap;
  final User? user;
  final DailySummaryFilters filters;
  final DateTime? lastUpdatedAt;
  final bool autoRefreshActive;
  final ValueChanged<DailySummaryFilters> onChanged;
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
                    final picked = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 1)),
                      initialDate: filters.date.toLocal(),
                    );
                    if (picked != null) {
                      onChanged(
                        DailySummaryFilters(
                          date: DateTime.utc(
                            picked.year,
                            picked.month,
                            picked.day,
                          ),
                          centerId: filters.centerId,
                        ),
                      );
                      onApply();
                    }
                  },
                  icon: const Icon(Icons.calendar_today),
                  label: Text(DateFormat.yMMMd().format(filters.date.toLocal())),
                ),
                if (isOwner && centers.length > 1)
                  DropdownMenu<String?>(
                    label: const Text('Outlet'),
                    initialSelection: filters.centerId,
                    dropdownMenuEntries: [
                      const DropdownMenuEntry<String?>(
                        value: null,
                        label: 'All outlets',
                      ),
                      for (final center in centers)
                        DropdownMenuEntry<String?>(
                          value: center.centerId,
                          label: center.name,
                        ),
                    ],
                    onSelected: (value) {
                      onChanged(
                        DailySummaryFilters(
                          date: filters.date,
                          centerId: value,
                        ),
                      );
                      onApply();
                    },
                  ),
              ],
            ),
            if (autoRefreshActive || lastUpdatedAt != null) ...[
              const SizedBox(height: 8),
              Text(
                autoRefreshActive
                    ? 'Live · refreshes every 2 min (6 AM–10 PM)${lastUpdatedAt == null ? '' : ' · Updated ${DateFormat.jm().format(lastUpdatedAt!)}'}'
                    : 'Updated ${DateFormat.jm().format(lastUpdatedAt!)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OutletSummaryCards extends StatelessWidget {
  const _OutletSummaryCards({
    required this.outlet,
    required this.showFinancial,
    required this.showOperations,
  });

  final DailySummaryOutlet outlet;
  final bool showFinancial;
  final bool showOperations;

  @override
  Widget build(BuildContext context) {
    final tiles = <Widget>[];

    if (showFinancial) {
      tiles.addAll([
        _SummaryMetricCard(
          title: 'Total collected',
          value: formatInr(outlet.totalCollected ?? 0),
          icon: Icons.payments_outlined,
        ),
        _SummaryMetricCard(
          title: 'Cash collected',
          value: formatInr(outlet.cashCollected ?? 0),
          icon: Icons.money,
        ),
        _SummaryMetricCard(
          title: 'UPI collected',
          value: formatInr(outlet.upiCollected ?? 0),
          icon: Icons.qr_code,
        ),
      ]);
    }

    if (showOperations) {
      tiles.add(
        _SummaryMetricCard(
          title: 'Total vehicles',
          value: '${outlet.vehicleCount ?? 0}',
          icon: Icons.directions_car_outlined,
        ),
      );
      for (final job in outlet.vehiclesByJobType) {
        tiles.add(
          _SummaryMetricCard(
            title: job.jobType,
            value: '${job.vehicleCount}',
            icon: Icons.local_car_wash_outlined,
          ),
        );
      }
    }

    if (tiles.isEmpty) {
      return Card(
        child: ListTile(
          title: Text(outlet.name),
          subtitle: Text(
            showFinancial || showOperations
                ? 'No completed jobs recorded for this outlet on the selected day.'
                : 'You do not have permission to view summary metrics.',
          ),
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

class _SummaryMetricCard extends StatelessWidget {
  const _SummaryMetricCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: colorScheme.primary),
            const SizedBox(height: 8),
            Text(title, style: Theme.of(context).textTheme.labelMedium),
            const Spacer(),
            Text(value, style: Theme.of(context).textTheme.titleLarge),
          ],
        ),
      ),
    );
  }
}
