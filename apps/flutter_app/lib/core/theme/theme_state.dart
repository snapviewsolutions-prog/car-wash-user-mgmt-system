import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/secure_storage_service.dart';
import 'app_colors.dart';
import 'app_theme.dart';
import '../di/providers.dart';

enum ThemePreset {
  goldenPremium('golden_premium', 'Golden Premium', 'Pitch black with golden accents'),
  classicObsidian('classic_obsidian', 'Classic Obsidian', 'Black with off-white highlights'),
  skyBreeze('sky_breeze', 'Sky Breeze', 'Slate with sky blue accents');

  const ThemePreset(this.storageKey, this.label, this.subtitle);

  final String storageKey;
  final String label;
  final String subtitle;

  static ThemePreset fromStorageKey(String? key) {
    return ThemePreset.values.firstWhere(
      (preset) => preset.storageKey == key,
      orElse: () => ThemePreset.goldenPremium,
    );
  }
}

enum ImageStorageType {
  local('local', 'Local device'),
  cloud('cloud', 'Cloud (S3 / API)');

  const ImageStorageType(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static ImageStorageType fromStorageKey(String? key) {
    return ImageStorageType.values.firstWhere(
      (type) => type.storageKey == key,
      orElse: () => ImageStorageType.cloud,
    );
  }
}

class ThemePalette {
  const ThemePalette({
    required this.background,
    required this.surfaceCard,
    required this.surfaceElevated,
    required this.primary,
    required this.primaryHover,
    required this.onPrimary,
    required this.textPrimary,
    required this.textMuted,
    required this.border,
    required this.success,
    required this.danger,
    required this.bodyHalo,
  });

  final Color background;
  final Color surfaceCard;
  final Color surfaceElevated;
  final Color primary;
  final Color primaryHover;
  final Color onPrimary;
  final Color textPrimary;
  final Color textMuted;
  final Color border;
  final Color success;
  final Color danger;
  final Color bodyHalo;

  static ThemePalette forPreset(ThemePreset preset) {
    return switch (preset) {
      ThemePreset.goldenPremium => const ThemePalette(
          background: AppColors.background,
          surfaceCard: AppColors.surfaceCard,
          surfaceElevated: AppColors.surfaceElevated,
          primary: AppColors.primary,
          primaryHover: AppColors.primaryHover,
          onPrimary: AppColors.onPrimary,
          textPrimary: AppColors.textPrimary,
          textMuted: AppColors.textMuted,
          border: AppColors.border,
          success: AppColors.success,
          danger: AppColors.danger,
          bodyHalo: AppColors.bodyHalo,
        ),
      ThemePreset.classicObsidian => const ThemePalette(
          background: Color(0xFF0A0A0A),
          surfaceCard: Color(0xFF141414),
          surfaceElevated: Color(0xFF1C1C1C),
          primary: Color(0xFFF5F5F5),
          primaryHover: Color(0xFFE5E5E5),
          onPrimary: Color(0xFF0A0A0A),
          textPrimary: Color(0xFFF5F5F5),
          textMuted: Color(0xFFA3A3A3),
          border: Color(0xFF2E2E2E),
          success: Color(0xFF22C55E),
          danger: Color(0xFFEF4444),
          bodyHalo: Color(0x1AF5F5F5),
        ),
      ThemePreset.skyBreeze => const ThemePalette(
          background: Color(0xFF0F172A),
          surfaceCard: Color(0xFF1E293B),
          surfaceElevated: Color(0xFF334155),
          primary: Color(0xFF38BDF8),
          primaryHover: Color(0xFF0EA5E9),
          onPrimary: Color(0xFF0F172A),
          textPrimary: Color(0xFFF8FAFC),
          textMuted: Color(0xFF94A3B8),
          border: Color(0xFF475569),
          success: Color(0xFF34D399),
          danger: Color(0xFFF87171),
          bodyHalo: Color(0x2638BDF8),
        ),
    };
  }
}

class ThemeStateData {
  const ThemeStateData({
    required this.preset,
    this.emblemUrl,
    this.imageStorage = ImageStorageType.cloud,
    this.reservationStatus,
  });

  final ThemePreset preset;
  final String? emblemUrl;
  final ImageStorageType imageStorage;
  final String? reservationStatus;

  ThemePalette get palette => ThemePalette.forPreset(preset);

  ThemeStateData copyWith({
    ThemePreset? preset,
    String? emblemUrl,
    ImageStorageType? imageStorage,
    String? reservationStatus,
    bool clearEmblem = false,
  }) {
    return ThemeStateData(
      preset: preset ?? this.preset,
      emblemUrl: clearEmblem ? null : (emblemUrl ?? this.emblemUrl),
      imageStorage: imageStorage ?? this.imageStorage,
      reservationStatus: reservationStatus ?? this.reservationStatus,
    );
  }
}

class ThemeStateNotifier extends AsyncNotifier<ThemeStateData> {
  SecureStorageService get _storage => ref.read(secureStorageProvider);

  @override
  Future<ThemeStateData> build() => _load();

  Future<ThemeStateData> _load() async {
    final preset = ThemePreset.fromStorageKey(await _storage.readThemePreset());
    final emblemUrl = await _storage.readBrandEmblemUrl();
    final imageStorage =
        ImageStorageType.fromStorageKey(await _storage.readImageStorageType());
    final reservationStatus = await _storage.readStorageReservationStatus();
    return ThemeStateData(
      preset: preset,
      emblemUrl: emblemUrl,
      imageStorage: imageStorage,
      reservationStatus: reservationStatus,
    );
  }

  Future<void> saveAppearance({
    required ThemePreset preset,
    String? emblemUrl,
    required ImageStorageType imageStorage,
    String? reservationStatus,
  }) async {
    await _storage.writeThemePreset(preset.storageKey);
    await _storage.writeBrandEmblemUrl(emblemUrl);
    await _storage.writeImageStorageType(imageStorage.storageKey);
    if (reservationStatus != null) {
      await _storage.writeStorageReservationStatus(reservationStatus);
    }
    state = AsyncData(
      ThemeStateData(
        preset: preset,
        emblemUrl: emblemUrl,
        imageStorage: imageStorage,
        reservationStatus: reservationStatus,
      ),
    );
  }

  Future<void> reload() async {
    state = const AsyncLoading();
    state = AsyncData(await _load());
  }
}

final themeStateProvider =
    AsyncNotifierProvider<ThemeStateNotifier, ThemeStateData>(
  ThemeStateNotifier.new,
);

/// Convenience for widgets that need the active [ThemeData].
final appThemeProvider = Provider<ThemeData>((ref) {
  final themeState = ref.watch(themeStateProvider);
  final palette = themeState.value?.palette ?? ThemePalette.forPreset(ThemePreset.goldenPremium);
  return AppTheme.fromPalette(palette);
});

final shellBackgroundProvider = Provider<BoxDecoration>((ref) {
  final themeState = ref.watch(themeStateProvider);
  final palette = themeState.value?.palette ?? ThemePalette.forPreset(ThemePreset.goldenPremium);
  return AppTheme.shellBackgroundFor(palette);
});

final systemUiOverlayStyleProvider = Provider<SystemUiOverlayStyle>((ref) {
  final themeState = ref.watch(themeStateProvider);
  final palette = themeState.value?.palette ?? ThemePalette.forPreset(ThemePreset.goldenPremium);
  return AppTheme.systemUiOverlayStyleFor(palette);
});
