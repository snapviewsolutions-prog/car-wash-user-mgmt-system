import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_app/core/theme/app_colors.dart';

ThemeData testTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      secondary: AppColors.primaryHover,
      error: AppColors.danger,
      onError: AppColors.textPrimary,
      surface: AppColors.surfaceCard,
      onSurface: AppColors.textPrimary,
      onSurfaceVariant: AppColors.textMuted,
      outline: AppColors.border,
      secondaryContainer: AppColors.surfaceElevated,
      onSecondaryContainer: AppColors.textPrimary,
    ),
  );
}

Widget pumpHarness({required Widget child}) {
  return ProviderScope(
    child: MaterialApp(
      theme: testTheme(),
      home: Scaffold(body: child),
    ),
  );
}
