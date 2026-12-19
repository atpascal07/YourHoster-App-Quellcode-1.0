import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/android/android_theme.dart';
import '../design/design_scope.dart';
import '../design/ios/ios_theme.dart';
import 'router.dart';

/// App-Root: Design-Scope (iOS/Android) + MaterialApp.router.
class YourHosterApp extends ConsumerWidget {
  const YourHosterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final target = Platform.isIOS ? DesignTarget.ios : DesignTarget.android;

    // Android: Dynamic Color (Monet) aus dem Wallpaper, Phase 6.
    final future = target == DesignTarget.android
        ? DynamicColorBuilder.getDynamicColorSchemes()
        : Future<ColorSchemes?>.value(null);

    return DesignScope(
      target: target,
      child: FutureBuilder<ColorSchemes?>(
        future: future,
        builder: (context, snap) {
          final dyn = snap.data;
          return MaterialApp.router(
            title: 'Your Hoster',
            debugShowCheckedModeBanner: false,
            theme: target == DesignTarget.ios
                ? buildIosMaterialTheme(Brightness.light)
                : buildAndroidTheme(Brightness.light,
                    dynamicScheme: dyn?.light),
            darkTheme: target == DesignTarget.ios
                ? buildIosMaterialTheme(Brightness.dark)
                : buildAndroidTheme(Brightness.dark, dynamicScheme: dyn?.dark),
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
