import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../domain/entities/job.dart';
import 'delivery_time_chip.dart';
import 'bay_chip.dart';
import 'job_status_badge.dart';
import 'loyalty_tier_badge.dart';

class QueueJobCard extends StatelessWidget {
  const QueueJobCard({
    required this.job,
    required this.onTap,
    required this.onCapture,
    required this.onCancel,
    this.onStart,
    this.onComplete,
    this.onAddService,
    this.bottomActions,
    super.key,
  });

  final Job job;
  final VoidCallback onTap;
  final VoidCallback onCapture;
  final VoidCallback onCancel;
  final VoidCallback? onStart;
  final VoidCallback? onComplete;
  final VoidCallback? onAddService;
  final Widget? bottomActions;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final position = job.queuePosition;

    return Slidable(
      key: ValueKey(job.jobId),
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        extentRatio: 0.45,
        children: [
          if (onAddService != null)
            SlidableAction(
              onPressed: (_) => onAddService!(),
              backgroundColor: colorScheme.tertiaryContainer,
              foregroundColor: colorScheme.onTertiaryContainer,
              icon: Icons.playlist_add,
              label: 'Add service',
            ),
          SlidableAction(
            onPressed: (_) => onCapture(),
            backgroundColor: colorScheme.secondaryContainer,
            foregroundColor: colorScheme.onSecondaryContainer,
            icon: Icons.camera_alt_outlined,
            label: 'Photos',
          ),
          SlidableAction(
            onPressed: (_) => onCancel(),
            backgroundColor: colorScheme.error,
            foregroundColor: colorScheme.onError,
            icon: Icons.cancel_outlined,
            label: 'Cancel',
          ),
        ],
      ),
      child: Card(
        color: job.deadlineWarning
            ? colorScheme.errorContainer.withValues(alpha: 0.35)
            : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 18,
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
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: onTap,
                                borderRadius: BorderRadius.circular(8),
                                child: Text(
                                  job.displayPlate,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            DeliveryTimeChip(job: job),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _metadataLine(job),
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            JobStatusBadge(status: job.status),
                            if (job.loyaltyTier != null)
                              LoyaltyTierBadge(
                                tier: job.loyaltyTier!,
                                compact: true,
                              ),
                            if (job.bayId != null)
                              BayChip(
                                bayId: job.bayId!,
                                centerId: job.centerId,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (bottomActions != null) ...[
                const SizedBox(height: 12),
                bottomActions!,
              ] else if (_primaryActionLabel(job) != null) ...[
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _primaryAction(job),
                  child: Text(_primaryActionLabel(job)!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _metadataLine(Job job) {
    final washType = job.jobType ?? 'Wash';
    final subtitle = job.vehicleSubtitle;
    if (subtitle == null || subtitle.isEmpty) {
      return washType;
    }
    return '$subtitle • $washType';
  }

  static String? primaryActionLabelFor(Job job) {
    if (job.isWaitingInQueue) {
      return 'START WASH';
    }
    if (job.isInProgress) {
      return 'COMPLETE';
    }
    if (job.isAwaitingPayment) {
      return null;
    }
    return 'VIEW JOB';
  }

  static String? _primaryActionLabel(Job job) => primaryActionLabelFor(job);

  VoidCallback? _primaryAction(Job job) {
    if (job.isWaitingInQueue && onStart != null) {
      return onStart;
    }
    if (job.isInProgress && onComplete != null) {
      return onComplete;
    }
    return onTap;
  }
}
