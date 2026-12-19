import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../design/design_scope.dart';
import '../../design/ios/glass.dart';
import '../../design/shared/app_colors.dart';

/// Tab-Shell: 5 Tabs mit eigenem Navigator (Push-Stack pro Tab).
///
/// Tab-Reihenfolge und -Titel identisch zur Alt-App:
/// Übersicht · Dienste · Support · Finanzen · Konto.
///
/// iOS: Liquid-Glass-TabBar (Phase 5). Android: M3 NavigationBar.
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

    final items = [
      if (isIOS) ...[
        const BottomNavigationBarItem(
          icon: Icon(CupertinoIcons.home),
          activeIcon: Icon(CupertinoIcons.home, color: BrandColors.accentText),
          label: 'Übersicht',
        ),
        const BottomNavigationBarItem(
          icon: Icon(CupertinoIcons.layers_alt),
          activeIcon:
              Icon(CupertinoIcons.layers_alt, color: BrandColors.accentText),
          label: 'Dienste',
        ),
        const BottomNavigationBarItem(
          icon: Icon(CupertinoIcons.question_circle),
          activeIcon:
              Icon(CupertinoIcons.question_circle, color: BrandColors.accentText),
          label: 'Support',
        ),
        const BottomNavigationBarItem(
          icon: Icon(CupertinoIcons.creditcard),
          activeIcon:
              Icon(CupertinoIcons.creditcard, color: BrandColors.accentText),
          label: 'Finanzen',
        ),
        const BottomNavigationBarItem(
          icon: Icon(CupertinoIcons.person_circle),
          activeIcon:
              Icon(CupertinoIcons.person_circle, color: BrandColors.accentText),
          label: 'Konto',
        ),
      ],
    ];

    return Scaffold(
      body: shell,
      bottomNavigationBar: isIOS
          ? GlassTabBar(
              currentIndex: shell.currentIndex,
              onTap: _go,
              items: items,
            )
          : NavigationBar(
              selectedIndex: shell.currentIndex,
              onDestinationSelected: _go,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'Übersicht',
                ),
                NavigationDestination(
                  icon: Icon(Icons.layers_outlined),
                  selectedIcon: Icon(Icons.layers),
                  label: 'Dienste',
                ),
                NavigationDestination(
                  icon: Icon(Icons.support_agent_outlined),
                  selectedIcon: Icon(Icons.support_agent),
                  label: 'Support',
                ),
                NavigationDestination(
                  icon: Icon(Icons.euro_outlined),
                  selectedIcon: Icon(Icons.euro),
                  label: 'Finanzen',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Konto',
                ),
              ],
            ),
    );
  }
}
