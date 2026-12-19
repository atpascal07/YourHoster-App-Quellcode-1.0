import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../design/design_scope.dart';

/// Tab-Shell: 5 Tabs mit eigenem Navigator (Push-Stack pro Tab).
///
/// Tab-Reihenfolge und -Titel identisch zur Alt-App:
/// Übersicht · Dienste · Support · Finanzen · Konto.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _titles = [
    'Übersicht',
    'Dienste',
    'Support',
    'Finanzen',
    'Konto',
  ];

  void _go(int index) {
    if (index == shell.currentIndex) return; // Tap auf aktiven Tab: nichts
    shell.goBranch(index);
  }

  @override
  Widget build(BuildContext context) {
    final isIOS = DesignScope.isIOS(context);

    return Scaffold(
      body: shell,
      bottomNavigationBar: isIOS
          ? CupertinoTabBar(
              currentIndex: shell.currentIndex,
              onTap: _go,
              backgroundColor:
                  CupertinoColors.systemBackground.withValues(alpha: 0.8),
              activeColor: BrandBarColors.accent,
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.home),
                  label: 'Übersicht',
                ),
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.layers_alt),
                  label: 'Dienste',
                ),
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.lifebuoy),
                  label: 'Support',
                ),
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.euro_circle),
                  label: 'Finanzen',
                ),
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.person_circle),
                  label: 'Konto',
                ),
              ],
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

/// Hilfs-Farben für die iOS-TabBar (Phase 5 ersetzt sie durch Glass).
abstract final class BrandBarColors {
  static const Color accent = Color(0xFF7C9BFF);
}

/// Platzhalter für Screens, die in Phase 4 migriert werden.
/// (Wird vor dem Release vollständig ersetzt – kein funktionaler Verlust.)
class MigrationPlaceholder extends StatelessWidget {
  const MigrationPlaceholder({super.key, required this.title, required this.phase});

  final String title;
  final int phase;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.construction_outlined,
                  size: 48,
                  color: Theme.of(context).colorScheme.outline,
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  'Migration Phase $phase – wird als Nächstes übernommen.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
