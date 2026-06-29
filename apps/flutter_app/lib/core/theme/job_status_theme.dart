import 'package:flutter/material.dart';

import 'app_colors.dart';

abstract final class JobStatusTheme {
  static String labelForStatus(String status) {
    return switch (status) {
      'Queued' || 'Pending' => 'Waiting',
      'InProgress' => 'In Progress',
      'AwaitingPayment' => 'Ready for Payment',
      'Completed' => 'Completed',
      'Cancelled' => 'Cancelled',
      _ => status,
    };
  }

  static Color colorForStatus(String status) {
    return switch (status) {
      'Queued' || 'Pending' => AppColors.statusPending,
      'InProgress' => AppColors.statusProgress,
      'AwaitingPayment' => AppColors.statusCompleted,
      'Completed' => AppColors.statusCompleted,
      'Cancelled' => AppColors.statusCancelled,
      _ => AppColors.textMuted,
    };
  }
}
