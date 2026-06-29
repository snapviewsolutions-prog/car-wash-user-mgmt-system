import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';
import 'theme_state.dart';

abstract final class AppTheme {
  static const radiusCard = 16.0;
  static const radiusControl = 12.0;

  static ThemeData get dark => fromPalette(ThemePalette.forPreset(ThemePreset.goldenPremium));

  static ThemeData fromPalette(ThemePalette palette) {
    final colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: palette.primary,
      onPrimary: palette.onPrimary,
      secondary: palette.primaryHover,
      onSecondary: palette.onPrimary,
      error: palette.danger,
      onError: palette.textPrimary,
      surface: palette.surfaceCard,
      onSurface: palette.textPrimary,
      surfaceContainerHighest: palette.surfaceElevated,
      outline: palette.border,
    );

    final baseText = GoogleFonts.outfitTextTheme(
      ThemeData(brightness: Brightness.dark).textTheme,
    ).apply(
      bodyColor: palette.textPrimary,
      displayColor: palette.textPrimary,
    );

    final textTheme = baseText.copyWith(
      headlineLarge: _headingStyle(baseText.headlineLarge, palette),
      headlineMedium: _headingStyle(baseText.headlineMedium, palette),
      headlineSmall: _headingStyle(baseText.headlineSmall, palette),
      titleLarge: _headingStyle(baseText.titleLarge, palette, fontSize: 20),
      titleMedium: baseText.titleMedium?.copyWith(
        color: palette.primary,
        fontWeight: FontWeight.w700,
      ),
      labelLarge: baseText.labelLarge?.copyWith(
        color: palette.onPrimary,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
      bodyMedium: baseText.bodyMedium?.copyWith(color: palette.textPrimary),
      bodySmall: baseText.bodySmall?.copyWith(color: palette.textMuted),
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(radiusControl),
      borderSide: BorderSide(color: palette.border),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: Colors.transparent,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        foregroundColor: palette.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        systemOverlayStyle: systemUiOverlayStyleFor(palette),
        titleTextStyle: GoogleFonts.outfit(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: palette.primary,
          letterSpacing: 0.5,
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.surfaceCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: BorderSide(color: palette.border),
        ),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: DividerThemeData(
        color: palette.border,
        thickness: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surfaceElevated,
        labelStyle: GoogleFonts.outfit(
          color: palette.textMuted,
          fontWeight: FontWeight.w500,
        ),
        hintStyle: GoogleFonts.outfit(color: palette.textMuted),
        prefixStyle: GoogleFonts.outfit(
          color: palette.textPrimary,
          fontWeight: FontWeight.w600,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: palette.primary, width: 2),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: palette.danger),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.primary,
          foregroundColor: palette.onPrimary,
          disabledBackgroundColor: palette.primary.withValues(alpha: 0.4),
          disabledForegroundColor: palette.onPrimary.withValues(alpha: 0.6),
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusControl),
          ),
          textStyle: GoogleFonts.outfit(
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.textMuted,
          textStyle: GoogleFonts.outfit(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.textPrimary,
          disabledForegroundColor: palette.textMuted.withValues(alpha: 0.5),
          side: BorderSide(color: palette.border),
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusControl),
          ),
          textStyle: GoogleFonts.outfit(fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: palette.primary,
        foregroundColor: palette.onPrimary,
        extendedTextStyle: GoogleFonts.outfit(
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: palette.onPrimary,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusControl),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.surfaceElevated,
        indicatorColor: palette.primary,
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.outfit(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? palette.onPrimary : palette.textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? palette.onPrimary : palette.textMuted,
            size: 22,
          );
        }),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
      ),
      listTileTheme: ListTileThemeData(
        tileColor: palette.surfaceElevated,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(radiusCard)),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.primary,
        linearTrackColor: palette.border,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.surfaceElevated,
        contentTextStyle: GoogleFonts.outfit(color: palette.textPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusControl),
          side: BorderSide(color: palette.border),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: palette.primary),
        ),
        titleTextStyle: GoogleFonts.outfit(
          color: palette.primary,
          fontWeight: FontWeight.w700,
          fontSize: 20,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: palette.surfaceElevated,
        side: BorderSide(color: palette.border),
        labelStyle: GoogleFonts.outfit(color: palette.textPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }

  static TextStyle? _headingStyle(
    TextStyle? base,
    ThemePalette palette, {
    double? fontSize,
  }) {
    return GoogleFonts.outfit(
      fontSize: fontSize ?? base?.fontSize,
      fontWeight: FontWeight.w700,
      color: palette.primary,
      letterSpacing: 1,
    );
  }

  static SystemUiOverlayStyle systemUiOverlayStyleFor(ThemePalette palette) {
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: palette.background,
      systemNavigationBarIconBrightness: Brightness.light,
    );
  }

  static const systemUiOverlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: AppColors.background,
    systemNavigationBarIconBrightness: Brightness.light,
  );

  static BoxDecoration shellBackgroundFor(ThemePalette palette) {
    return BoxDecoration(
      color: palette.background,
      gradient: RadialGradient(
        center: const Alignment(0, -1),
        radius: 1.2,
        colors: [
          palette.bodyHalo,
          Colors.transparent,
        ],
        stops: const [0, 0.5],
      ),
    );
  }

  static BoxDecoration get shellBackground => shellBackgroundFor(
        ThemePalette.forPreset(ThemePreset.goldenPremium),
      );
}
