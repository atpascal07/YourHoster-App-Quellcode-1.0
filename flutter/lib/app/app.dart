import 'dart:io';

import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design/android/android_theme.dart';
import '../design/design_scope.dart';
import '../design/ios/ios_theme.dart';
import 'router.dart';

/// App-Root: Design-Scope (iOS/Android) + `AdaptiveApp.router`.
///
/// - **iOS**: `AdaptiveApp` nutzt `CupertinoApp` und rendert auf iOS 26+
///   echtes natives Apple Liquid Glass (UIToolbar/UITabBar/UIAlertController
///   des Systems) über `adaptive_platform_ui`. Kein eigener Swift-Code,
///   Deployment-Target bleibt bei iOS 15 (Fallback Cupertino < 26).
/// - **Android**: `MaterialApp` mit M3-Theme + Dynamic Color (Monet).
/// - **Logik unverändert**: Router, Riverpod, API und Datenmodelle sind
///   identisch zum Stand vor dem UI-Umbau; es wird nur die visuelle Schicht
///   getauscht.
class YourHosterApp extends ConsumerWidget {
  const YourHosterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final target = Platform.isIOS ? DesignTarget.ios : DesignTarget.android;

    // Dynamic Color (Monet) aus dem Wallpaper; auf iOS bzw. ohne System-
    // Unterstützung liefert der Builder null → Marken-Seed als Fallback.
    // First-Frame-Gate: UiKitView-/Glas-Plattformviews dürfen erst
    // entstehen, wenn der allererste Flutter-Frame fertig gerendert ist –
    // sonst stürzt die App auf dem Startbildschirm ab (weiß → sofort zu).
    return _FirstFrameGate(
      child: DesignScope(
      target: target,
      child: DynamicColorBuilder(
        builder: (lightDynamic, darkDynamic) {
          // Dynamic-Farben in unsere material_ui-ColorScheme-Welt übersetzen
          // (Typen per Inference – kein flutter/material-Import nötig).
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

          final materialLight = target == DesignTarget.ios
              ? buildIosMaterialTheme(Brightness.light)
              : buildAndroidTheme(Brightness.light, dynamicScheme: dynLight);
          final materialDark = target == DesignTarget.ios
              ? buildIosMaterialTheme(Brightness.dark)
              : buildAndroidTheme(Brightness.dark, dynamicScheme: dynDark);

          return AdaptiveApp.router(
            routerConfig: router,
            title: 'Your Hoster',
            themeMode: ThemeMode.system,
            materialLightTheme: materialLight,
            materialDarkTheme: materialDark,
            cupertinoLightTheme: buildIosCupertinoTheme(Brightness.light),
            cupertinoDarkTheme: buildIosCupertinoTheme(Brightness.dark),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('de')],
            builder: (context, child) {
              if (target == DesignTarget.android) {
                return child ?? const SizedBox();
              }
              // iOS (CupertinoApp): Material-Anker für die Material-Widgets
              // unserer bestehenden Screens (ListTile, Buttons, Dialoge …) –
              // Farben weiterhin aus dem iOS-Theme, Glass steuert das System
              // (keine deckenden Hintergründe auf Glas-Komponenten).
              final brightness = MediaQuery.platformBrightnessOf(context);
              return Theme(
                data: brightness == Brightness.dark ? materialDark : materialLight,
                child: Material(
                  type: MaterialType.transparency,
                  child: child ?? const SizedBox(),
                ),
              );
            },
          );
        },
      ),
      ),
    );
  }
}

/// Rendert zunächst nur einen leeren Frame und gibt den App-Kind-Knoten
/// frei, sobald der erste Frame vollständig abgeschlossen ist (plus kurze
/// Pause). Damit werden Plattformviews (UiKitView des Glas-Systems) nie
/// während der Engine-Initialisierung erzeugt – die bekannte Ursache für
/// „App öffnet → weißes Bild → sofort wieder zu“.
class _FirstFrameGate extends StatefulWidget {
  const _FirstFrameGate({required this.child});

  final Widget child;

  @override
  State<_FirstFrameGate> createState() => _FirstFrameGateState();
}

class _FirstFrameGateState extends State<_FirstFrameGate> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 50), () {
        if (mounted) setState(() => _ready = true);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const ColoredBox(color: Color(0xFFFFFFFF));
    return widget.child;
  }
}
