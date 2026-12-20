import 'package:flutter/widgets.dart';

/// Welches Designsystem die App gerade verwendet.
enum DesignTarget { ios, android }

/// Notbremse für natives Apple Liquid Glass (UiKitView-Plattformviews).
///
/// `false` zwingt alle Komponenten auf die Fallback-Widgets
/// (Cupertino/Material, rein gezeichnet – keine Plattformviews).
/// Nur umstellen, wenn die Glas-Views auf einem Gerät abstürzen;
/// das First-Frame-Gate in `app.dart` verhindert bereits den
/// Startcrash durch Plattformviews im allerersten Frame.
const bool kUseLiquidGlass = true;

/// Trägt die Plattform-Entscheidung im Widget-Tree.
///
/// Die UI-Komponenten wählen über diesen Scope ihr Designsystem
/// (`IOSComponents` vs. `AndroidComponents`); Business-Logik, API,
/// Modelle und Navigation bleiben plattformübergreifend identisch.
class DesignScope extends InheritedWidget {
  const DesignScope({
    super.key,
    required this.target,
    required super.child,
  });

  final DesignTarget target;

  static DesignTarget of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<DesignScope>();
    return scope?.target ?? DesignTarget.android;
  }

  static bool isIOS(BuildContext context) => of(context) == DesignTarget.ios;

  @override
  bool updateShouldNotify(DesignScope oldWidget) =>
      target != oldWidget.target;
}
