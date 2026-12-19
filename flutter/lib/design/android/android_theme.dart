import 'package:material_ui/material_ui.dart';

import '../shared/app_colors.dart';

/// Android-Designsystem (Phase 6: Material Design 3 + Expressive).
///
/// Phase 3 liefert die M3-Theme-Basis mit Marken-Akzent;
/// Dynamic Color (Monet) und Expressive-Details kommen in Phase 6.
/// Grundlage: https://developer.android.com/design/ui

ThemeData buildAndroidTheme(Brightness brightness, {ColorScheme? dynamicScheme}) {
  final isDark = brightness == Brightness.dark;
  // Dynamic Color (Monet): Wallpaper-Farben, wenn verfügbar (Phase 6);
  // Fallback: Marken-Seed wie bisher.
  final scheme = (dynamicScheme != null
      ? dynamicScheme.copyWith(
          error: BrandColors.error,
          primary: dynamicScheme.primary,
        )
      : ColorScheme.fromSeed(
          seedColor: BrandColors.accent,
          brightness: brightness,
        ))
      .copyWith(
    surface: isDark ? BrandColors.background : const Color(0xFFFDFBFF),
    onSurface: isDark ? BrandColors.text : const Color(0xFF1A1C1E),
    surfaceContainerHighest:
        isDark ? BrandColors.cardAlt : const Color(0xFFE6E0E9),
    error: BrandColors.error,
    primary: BrandColors.accent,
    onPrimary: Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    splashFactory: InkRipple.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerHighest,
      indicatorColor: scheme.primary.withValues(alpha: 0.16),
      elevation: 3,
      height: 80,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? BrandColors.card : Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppMetricsShape.field),
        borderSide: BorderSide.none,
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: BrandColors.accent,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppMetricsShape.button),
        ),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    cardTheme: CardThemeData(
      color: isDark ? BrandColors.card : Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppMetricsShape.card),
      ),
    ),
  );
}

/// M3-Formen (Expressive-Feinschliff in Phase 6).
abstract final class AppMetricsShape {
  static const double card = 24;
  static const double field = 12;
  static const double button = 28;
}
