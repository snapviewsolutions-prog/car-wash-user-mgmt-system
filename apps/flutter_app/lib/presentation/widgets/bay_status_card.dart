import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/bay_state.dart';
import '../../domain/entities/job.dart';

class BayStatusCard extends StatelessWidget {
  const BayStatusCard({
    required this.bayLabel,
    required this.occupancy,
    required this.onTap,
    super.key,
  });

  final String bayLabel;
  final BayOccupancy occupancy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = _accentForState(occupancy.state);
    final badgeLabel = _badgeForState(occupancy.state);
    final icon = _iconForState(occupancy.state);
    final job = occupancy.job;

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: accent, width: 2),
      ),
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.08),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      bayLabel.toUpperCase(),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: accent,
                            letterSpacing: 0.8,
                          ),
                    ),
                  ),
                  _StateBadge(label: badgeLabel, color: accent),
                ],
              ),
              const Spacer(),
              Icon(icon, size: 36, color: accent),
              const SizedBox(height: 12),
              if (job != null) ...[
                Text(
                  job.displayPlate,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  _jobSubtitle(job, occupancy.state),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ] else ...[
                Text(
                  'Ready for vehicle',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Tap to assign',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static Color _accentForState(BayState state) {
    return switch (state) {
      BayState.vacant => AppColors.success,
      BayState.reserved => AppColors.statusProgress,
      BayState.active => AppColors.statusPending,
    };
  }

  static String _badgeForState(BayState state) {
    return switch (state) {
      BayState.vacant => 'VACANT',
      BayState.reserved => 'RESERVED',
      BayState.active => 'ACTIVE',
    };
  }

  static IconData _iconForState(BayState state) {
    return switch (state) {
      BayState.vacant => Icons.check_circle_outline,
      BayState.reserved => Icons.schedule,
      BayState.active => Icons.local_car_wash,
    };
  }

  static String _jobSubtitle(Job job, BayState state) {
    final washType = job.jobType ?? 'Wash';
    return switch (state) {
      BayState.active => '$washType (In Progress)',
      BayState.reserved => '$washType (Queued)',
      BayState.vacant => washType,
    };
  }
}

class _StateBadge extends StatelessWidget {
  const _StateBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
