import 'package:flutter/material.dart';

import '../../core/theme/job_status_theme.dart';

class JobStatusBadge extends StatelessWidget {
  const JobStatusBadge({required this.status, super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = JobStatusTheme.colorForStatus(status);

    return Chip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.zero,
      backgroundColor: color.withValues(alpha: 0.15),
      side: BorderSide(color: color.withValues(alpha: 0.5)),
      label: Text(
        JobStatusTheme.labelForStatus(status),
        style: TextStyle(fontSize: 12, color: color),
      ),
    );
  }

  static String labelForStatus(String status) =>
      JobStatusTheme.labelForStatus(status);
}
