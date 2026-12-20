import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design_scope.dart';

/// Tab-Shell: 5 Tabs mit eigenem Navigator (Push-Stack pro Tab).
///
/// Tab-Reihenfolge und -Titel identisch zur Alt-App:
/// Übersicht · Dienste · Support · Finanzen · Konto.
///
/// `AdaptiveScaffold` + `AdaptiveBottomNavigationBar`: auf iOS 26+ die
/// echte native UITabBar mit Liquid Glass, auf iOS < 26 CupertinoTabBar,
/// auf Android die M3 NavigationBar. Keine deckenden Farben – das System
/// steuert Transparenz/Tint/Dunkelmodus (inkl. „Transparenz reduzieren").
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  void _go(int index) {
    if (index == shell.currentIndex) return; // Tap auf aktiven Tab: nichts
    shell.goBranch(index);
  }

  @override
  Widget build(BuildContext context) {
    final isIOS = DesignScope.isIOS(context);

    return AdaptiveScaffold(
      // Auf iOS 26+ liegt der Inhalt bereits unter der nativen Tabbar
      // (Refraction sichtbar); Android behält das M3-Standardverhalten.
      body: shell,
      bottomNavigationBar: AdaptiveBottomNavigationBar(
        // Kill-Switch: false = CupertinoTabBar-Fallback ohne Plattformview.
        useNativeBottomBar: kUseLiquidGlass,
        selectedIndex: shell.currentIndex,
        onTap: _go,
        items: [
          AdaptiveNavigationDestination(
            icon: isIOS ? CupertinoIcons.home : Icons.home_outlined,
            selectedIcon: isIOS ? CupertinoIcons.home : Icons.home,
            label: 'Übersicht',
          ),
          AdaptiveNavigationDestination(
            icon: isIOS ? CupertinoIcons.layers_alt : Icons.layers_outlined,
            selectedIcon: isIOS ? CupertinoIcons.layers_alt : Icons.layers,
            label: 'Dienste',
          ),
          AdaptiveNavigationDestination(
            icon:
                isIOS ? CupertinoIcons.question_circle : Icons.support_agent_outlined,
            selectedIcon:
                isIOS ? CupertinoIcons.question_circle : Icons.support_agent,
            label: 'Support',
          ),
          AdaptiveNavigationDestination(
            icon: isIOS ? CupertinoIcons.creditcard : Icons.euro_outlined,
            selectedIcon: isIOS ? CupertinoIcons.creditcard : Icons.euro,
            label: 'Finanzen',
          ),
          AdaptiveNavigationDestination(
            icon: isIOS ? CupertinoIcons.person_circle : Icons.person_outline,
            selectedIcon: isIOS ? CupertinoIcons.person_circle : Icons.person,
            label: 'Konto',
          ),
        ],
      ),
    );
  }
}
