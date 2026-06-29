import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../core/utils/bay_label_resolver.dart';

class BayChip extends ConsumerWidget {
  const BayChip({required this.bayId, this.centerId, super.key});

  final String bayId;
  final String? centerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(bootstrapProvider).value;
    final label = resolveBayLabel(bootstrap, bayId, centerId: centerId);

    return Chip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.zero,
      avatar: Icon(
        Icons.garage_outlined,
        size: 16,
        color: Theme.of(context).colorScheme.primary,
      ),
      label: Text(
        label,
        style: const TextStyle(fontSize: 12),
      ),
    );
  }
}
