import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/app_colors.dart';

/// iOS-Designsystem (Phase 5: Apple Liquid Glass, iOS 26).
///
/// Phase 3 liefert die Theme-Basis; die Glass-Komponenten
/// (GlassTabBar, GlassSheet, Spekular-Effekte …) kommen in Phase 5.
/// Grundlage: https://developer.apple.com/design/human-interface-guidelines/

CupertinoThemeData buildIosCupertinoTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  return CupertinoThemeData(
    brightness: brightness,
    primaryColor: BrandColors.accentText,
    scaffoldBackgroundColor:
        isDark ? BrandColors.background : const Color(0xFFF2F2F7),
    barBackgroundColor: CupertinoColors.systemBackground.withValues(
      alpha: isDark ? 0.72 : 0.72,
    ),
  );
}

/// Material-Theme für gemeinsame Widgets in iOS-Shell
/// (Cupertino-Widgets nutzen `buildIosCupertinoTheme`).
ThemeData buildIosMaterialTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: BrandColors.accent,
    brightness: brightness,
  ).copyWith(
    surface: isDark ? BrandColors.background : const Color(0xFFF2F2F7),
    onSurface: isDark ? BrandColors.text : const Color(0xFF1C1C1E),
    error: BrandColors.error,
  );
  return ThemeData(
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
    }),
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    splashFactory: NoSplash.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 34,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? BrandColors.card : Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: BrandColors.accent,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
