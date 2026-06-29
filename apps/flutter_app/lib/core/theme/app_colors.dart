import 'package:flutter/material.dart';

/// Palette from `demo_code/car-wash-user-mgmt-system/src/index.css` and
/// `packages/design-tokens/src/index.ts`.
abstract final class AppColors {
  static const background = Color(0xFF000000);
  static const surfaceCard = Color(0xFF121212);
  static const surfaceElevated = Color(0xFF1E1E1E);

  static const primary = Color(0xFFFFD700);
  static const primaryHover = Color(0xFFFDB931);
  static const onPrimary = Color(0xFF000000);

  static const textPrimary = Color(0xFFFFFFFF);
  static const textMuted = Color(0xFF9CA3AF);
  static const border = Color(0xFF333333);

  static const success = Color(0xFF10B981);
  static const danger = Color(0xFFEF4444);

  static const statusPending = Color(0xFFFFD700);
  static const statusProgress = Color(0xFF60A5FA);
  static const statusCompleted = Color(0xFF34D399);
  static const statusCancelled = danger;

  static const bodyHalo = Color(0x26FFD700);
}
