import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/android/android_theme.dart';
import '../design/design_scope.dart';
import '../design/ios/ios_theme.dart';
import 'router.dart';

/// App-Root: Design-Scope (iOS/Android) + MaterialApp.router.
///
/// Android: Dynamic Color (Monet) über `DynamicColorBuilder` (Phase 6) –
/// Fallback auf den Marken-Seed, wenn das Gerät keine Dynamic Colors
/// liefert (Android < 12, iOS, Tests).
class YourHosterApp extends ConsumerWidget {
  const YourHosterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final target = Platform.isIOS ? DesignTarget.ios : DesignTarget.android;

    return DesignScope(
      target: target,
      child: DynamicColorBuilder(
        builder: (lightDynamic, darkDynamic) {
          // Dynamic Color in die material_ui-ColorScheme-Welt übersetzen
          // (Typen per Inference – kein Import von flutter/material nötig).
          ColorScheme? dynLight;
          ColorScheme? dynDark;
          if (target == DesignTarget.android) {
            if (lightDynamic != null) {
              dynLight = ColorScheme.fromSeed(
                seedColor: lightDynamic.primary,
                brightness: Brightness.light,
              ).copyWith(
                primary: lightDynamic.primary,
                onPrimary: lightDynamic.onPrimary,
                primaryContainer: lightDynamic.primaryContainer,
                onPrimaryContainer: lightDynamic.onPrimaryContainer,
                secondary: lightDynamic.secondary,
                onSecondary: lightDynamic.onSecondary,
                secondaryContainer: lightDynamic.secondaryContainer,
                onSecondaryContainer: lightDynamic.onSecondaryContainer,
                tertiary: lightDynamic.tertiary,
                onTertiary: lightDynamic.onTertiary,
                tertiaryContainer: lightDynamic.tertiaryContainer,
                onTertiaryContainer: lightDynamic.onTertiaryContainer,
                surface: lightDynamic.surface,
                onSurface: lightDynamic.onSurface,
                surfaceContainerHighest: lightDynamic.surfaceContainerHighest,
              );
            }
            if (darkDynamic != null) {
              dynDark = ColorScheme.fromSeed(
                seedColor: darkDynamic.primary,
                brightness: Brightness.dark,
              ).copyWith(
                primary: darkDynamic.primary,
                onPrimary: darkDynamic.onPrimary,
                primaryContainer: darkDynamic.primaryContainer,
                onPrimaryContainer: darkDynamic.onPrimaryContainer,
                secondary: darkDynamic.secondary,
                onSecondary: darkDynamic.onSecondary,
                secondaryContainer: darkDynamic.secondaryContainer,
                onSecondaryContainer: darkDynamic.onSecondaryContainer,
                tertiary: darkDynamic.tertiary,
                onTertiary: darkDynamic.onTertiary,
                tertiaryContainer: darkDynamic.tertiaryContainer,
                onTertiaryContainer: darkDynamic.onTertiaryContainer,
                surface: darkDynamic.surface,
                onSurface: darkDynamic.onSurface,
                surfaceContainerHighest: darkDynamic.surfaceContainerHighest,
              );
            }
          }
          return MaterialApp.router(
            title: 'Your Hoster',
            debugShowCheckedModeBanner: false,
            theme: target == DesignTarget.ios
                ? buildIosMaterialTheme(Brightness.light)
                : buildAndroidTheme(Brightness.light, dynamicScheme: dynLight),
            darkTheme: target == DesignTarget.ios
                ? buildIosMaterialTheme(Brightness.dark)
                : buildAndroidTheme(Brightness.dark, dynamicScheme: dynDark),
            themeMode: ThemeMode.system,
            supportedLocales: const [Locale('de')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            routerConfig: router,
            builder: (context, child) {
              // Cupertino-Theme für iOS-Komponenten (TabBar, Sheets …).
              final brightness = Theme.of(context).brightness;
              if (target != DesignTarget.ios) return child ?? const SizedBox();
              return CupertinoTheme(
                data: buildIosCupertinoTheme(brightness),
                child: child ?? const SizedBox(),
              );
            },
          );
        },
      ),
    );
  }
}
