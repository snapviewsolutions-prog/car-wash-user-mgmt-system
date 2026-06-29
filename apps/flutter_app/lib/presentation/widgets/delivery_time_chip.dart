import 'package:flutter/material.dart';

import '../../core/utils/delivery_time.dart';
import '../../domain/entities/job.dart';

class DeliveryTimeChip extends StatelessWidget {
  const DeliveryTimeChip({required this.job, super.key});

  final Job job;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final label = deliveryLabel(job);

    final Color foreground;
    final Color background;
    if (job.deadlineWarning) {
      foreground = colorScheme.error;
      background = colorScheme.error.withValues(alpha: 0.15);
    } else if (job.isWaitingInQueue) {
      foreground = colorScheme.primary;
      background = colorScheme.primary.withValues(alpha: 0.15);
    } else {
      foreground = colorScheme.secondary;
      background = colorScheme.secondary.withValues(alpha: 0.15);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: foreground.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
