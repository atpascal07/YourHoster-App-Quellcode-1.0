import 'package:cupertino_ui/cupertino_ui.dart';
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
          icon: CupertinoIcons.home,
          activeIcon: CupertinoIcons.home,
          label: 'Übersicht',
        ),
        const BottomNavigationBarItem(
          icon: CupertinoIcons.layers_alt,
          activeIcon: CupertinoIcons.layers_alt,
          label: 'Dienste',
        ),
        const BottomNavigationBarItem(
          icon: CupertinoIcons.question_circle,
          activeIcon: CupertinoIcons.question_circle,
          label: 'Support',
        ),
        const BottomNavigationBarItem(
          icon: CupertinoIcons.creditcard,
          activeIcon: CupertinoIcons.creditcard,
          label: 'Finanzen',
        ),
        const BottomNavigationBarItem(
          icon: CupertinoIcons.person_circle,
          activeIcon: CupertinoIcons.person_circle,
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
