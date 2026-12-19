import 'package:material_ui/material_ui.dart'; // ignore: deprecated_member_use
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_controller.dart';
import '../features/auth/login_screen.dart';
import '../features/overview/overview_screen.dart';
import '../features/shell/app_shell.dart';

/// Router mit 5 Tabs (StatefulShell) + Push-Stack pro Tab.
///
/// Navigation entspricht der Alt-App: Login-Splash-Logik über den
/// Auth-Status, danach Tabs mit eigenem Stack (wie `push()`/`pop()`).
final routerProvider = Provider<GoRouter>((ref) {
  // Router nur neu bauen, wenn sich Status oder Fehler ändern –
  // Lade-/2FA-Zustände dürfen die Navigation nicht neu aufbauen.
  final status = ref.watch(
    authProvider.select((s) => (s.status, s.error)),
  );

  final router = GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      final (authStatus, _) = status;
      final location = state.matchedLocation;
      switch (authStatus) {
        case AuthStatus.unknown:
          return location == '/splash' ? null : '/splash';
        case AuthStatus.unauthenticated:
          return location == '/login' ? null : '/login';
        case AuthStatus.authenticated:
          if (location == '/login' || location == '/splash') return '/';
          return null;
      }
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const _SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(shell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => const OverviewScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/services',
              builder: (context, state) =>
                  const MigrationPlaceholder(title: 'Dienste', phase: 4),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/support',
              builder: (context, state) =>
                  const MigrationPlaceholder(title: 'Support', phase: 4),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/billing',
              builder: (context, state) =>
                  const MigrationPlaceholder(title: 'Finanzen', phase: 4),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/account',
              builder: (context, state) =>
                  const MigrationPlaceholder(title: 'Konto', phase: 4),
            ),
          ]),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CupertinoActivityIndicatorCompat()),
    );
  }
}

/// Kleiner plattformneutraler Spinner (vermeidet Cupertino-Import hier).
class CupertinoActivityIndicatorCompat extends StatelessWidget {
  const CupertinoActivityIndicatorCompat({super.key});

  @override
  Widget build(BuildContext context) {
    return const CircularProgressIndicator.adaptive();
  }
}
