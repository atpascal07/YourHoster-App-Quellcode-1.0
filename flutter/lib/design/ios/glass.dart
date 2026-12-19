import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/app_colors.dart';

/// Apple-Liquid-Glass-Bausteine (iOS 26).
///
/// Schichtaufbau wie im Human Interface Guidelines „Liquid Glass":
/// Hintergrund-Blur + Farbsättigung, abgerundete Geometrie, dezente
/// Randschattierung und ein spekularer Verlauf als Lichtkante.
/// Kein reiner Blur-Ersatz: Kante, Licht und Sättigung bilden die
/// „flüssige“ Glaswirkung.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.radius = 28,
    this.padding = EdgeInsets.zero,
    this.tint,
    this.borderColor,
    this.blur = 22,
    this.saturation = 1.8,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final Color? borderColor;
  final double blur;
  final double saturation;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseTint = tint ??
        (isDark
            ? Colors.white.withValues(alpha: .08)
            : Colors.white.withValues(alpha: .55));
    final edge = borderColor ??
        (isDark
            ? Colors.white.withValues(alpha: .14)
            : Colors.white.withValues(alpha: .75));

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: baseTint,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: edge, width: .8),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, .45, 1],
              colors: [
                Colors.white.withValues(alpha: isDark ? .10 : .35),
                Colors.white.withValues(alpha: isDark ? .03 : .10),
                Colors.black.withValues(alpha: isDark ? .18 : .06),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? .35 : .12),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Glass-TabBar: transparente Leiste mit Liquid-Glass-Untergrund,
/// Spekular-Lichtkante oben und aktivem Tab in Akzentfarbe.
class GlassTabBar extends StatelessWidget {
  const GlassTabBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<BottomNavigationBarItem> items;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: CupertinoColors.systemBackground
                .withValues(alpha: _isDark(context) ? .55 : .62),
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(
                    alpha: _isDark(context) ? .16 : .7),
                width: .8,
              ),
            ),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: _isDark(context) ? .12 : .4),
                Colors.transparent,
              ],
              stops: const [0, .5],
            ),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 52,
              child: Row(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onTap(i),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              i == currentIndex
                                  ? items[i].activeIcon
                                  : items[i].icon,
                              size: 24,
                              color: i == currentIndex
                                  ? BrandColors.accentText
                                  : CupertinoColors.secondaryLabel
                                      .resolveFrom(context),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              items[i].label ?? '',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: i == currentIndex
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: i == currentIndex
                                    ? BrandColors.accentText
                                    : CupertinoColors.secondaryLabel
                                        .resolveFrom(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

}

/// Flüssige Karte: Glass-Untergrund für Inhalte über scrollendem Grund.
class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return LiquidGlass(
      radius: 22,
      padding: padding ?? const EdgeInsets.all(18),
      child: child,
    );
  }
}

bool _isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;
