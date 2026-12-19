import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/account/account_screen.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/login_screen.dart';
import '../features/overview/overview_screen.dart';
import '../features/billing/billing_screen.dart';
import '../features/services/console_screen.dart';
import '../features/services/server_files.dart';
import '../features/services/server_game.dart';
import '../features/services/server_page_mods.dart';
import '../features/services/server_screen.dart';
import '../features/services/services_screen.dart';
import '../features/shell/app_shell.dart';
import '../features/support/help_screen.dart';
import '../features/support/support_screen.dart';
import '../features/shop/shop_screen.dart';
import '../features/team/team_screen.dart';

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
      // Übergangs-Platzhalter für noch nicht migrierte Push-Screens
      // (Shop, Ticket-Erstellung) – werden in Phase 4 ersetzt.
      GoRoute(
        path: '/soon/team',
        builder: (context, state) => const TeamScreen(),
        routes: [
          GoRoute(
            path: 'tickets',
            builder: (context, state) => const TeamTicketsScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) => TeamTicketScreen(
                  ticketId: int.parse(state.pathParameters['id']!),
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'servers',
            builder: (context, state) => const TeamServersScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/soon/shop',
        builder: (context, state) => const ShopScreen(),
      ),
      GoRoute(
        path: '/shop/plan/:id',
        builder: (context, state) => PlanScreen(
          planId: int.parse(state.pathParameters['id']!),
          test: state.uri.queryParameters['test'] == '1',
        ),
      ),
      GoRoute(
        path: '/soon/ticket-new',
        builder: (context, state) => NewTicketScreen(
          serverId: state.extra is int ? state.extra as int : null,
        ),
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
              builder: (context, state) => const ServicesScreen(),
            ),
            GoRoute(
              path: '/services/server/:id',
              builder: (context, state) => ServerScreen(
                serverId: int.parse(state.pathParameters['id']!),
              ),
              routes: [
                GoRoute(
                  path: 'console',
                  builder: (context, state) => ConsoleScreen(
                    serverId: int.parse(state.pathParameters['id']!),
                  ),
                ),
                // Sub-Screens: laufend in Phase 4 migriert – bis dahin
                // beschriftete Platzhalter (kein Funktionsverlust im Ziel).
                GoRoute(
                  path: 'backups',
                  builder: (context, state) => BackupsScreen(
                    serverId: int.parse(state.pathParameters['id']!),
                    serverName: state.extra as String?,
                  ),
                ),
                GoRoute(
                  path: 'databases',
                  builder: (context, state) => DatabasesScreen(
                    serverId: int.parse(state.pathParameters['id']!),
                    serverName: state.extra as String?,
                  ),
                ),
                GoRoute(
                  path: 'startup',
                  builder: (context, state) => StartupScreen(
                    serverId: int.parse(state.pathParameters['id']!),
                    serverName: state.extra as String?,
                  ),
                ),
                GoRoute(
                  path: 'members',
                  builder: (context, state) => MembersScreen(
                    serverId: int.parse(state.pathParameters['id']!),
                    serverName: state.extra as String?,
                  ),
                ),
                GoRoute(
                  path: 'players',
                  builder: (context, state) => PlayersScreen(
                    serverId: int.parse(state.pathParameters['id']!),
                    serverName: state.extra as String?,
                  ),
                ),
                GoRoute(
                  path: 'schedules',
                  builder: (context, state) => SchedulesScreen(
                    serverId: int.parse(state.pathParameters['id']!),
                    serverName: state.extra as String?,
                    minecraft: true,
                  ),
                ),
                GoRoute(
                  path: 'props',
                  builder: (context, state) => PropertiesScreen(
                    serverId: int.parse(state.pathParameters['id']!),
                    serverName: state.extra as String?,
                  ),
                ),
                GoRoute(
                  path: 'version',
                  builder: (context, state) => VersionScreen(
                    serverId: int.parse(state.pathParameters['id']!),
                    serverName: state.extra as String?,
                  ),
                ),
                GoRoute(
                  path: 'mods',
                  builder: (context, state) => ModsScreen(
                    serverId: int.parse(state.pathParameters['id']!),
                    serverName: state.extra as String?,
                  ),
                ),
                GoRoute(
                  path: 'page',
                  builder: (context, state) => PageScreen(
                    serverId: int.parse(state.pathParameters['id']!),
                    serverName: state.extra as String?,
                  ),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/support',
              builder: (context, state) => const SupportScreen(),
            ),
            GoRoute(
              path: '/support/ticket/:id',
              builder: (context, state) => TicketScreen(
                ticketId: int.parse(state.pathParameters['id']!),
              ),
            ),
            GoRoute(
              path: '/support/ticket-new',
              builder: (context, state) => const NewTicketScreen(),
            ),
            GoRoute(
              path: '/support/help',
              builder: (context, state) => const HelpScreen(),
            ),
            GoRoute(
              path: '/support/help/:id',
              builder: (context, state) => ArticleScreen(
                articleId: int.parse(state.pathParameters['id']!),
              ),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/billing',
              builder: (context, state) => const BillingScreen(),
            ),
            GoRoute(
              path: '/billing/wallet',
              builder: (context, state) => const WalletScreen(),
            ),
            GoRoute(
              path: '/billing/manage/:id',
              builder: (context, state) => ManageScreen(
                subId: int.parse(state.pathParameters['id']!),
              ),
            ),
            GoRoute(
              path: '/billing/change/:id',
              builder: (context, state) => ChangePlanScreen(
                subId: int.parse(state.pathParameters['id']!),
              ),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/account',
              builder: (context, state) => const AccountScreen(),
            ),
            GoRoute(
              path: '/account/profile',
              builder: (context, state) => const ProfileScreen(),
            ),
            GoRoute(
              path: '/account/address',
              builder: (context, state) => const AddressScreen(),
            ),
            GoRoute(
              path: '/account/security',
              builder: (context, state) => const SecurityScreen(),
            ),
            GoRoute(
              path: '/account/tokens',
              builder: (context, state) => const TokensScreen(),
            ),
            GoRoute(
              path: '/account/ideas',
              builder: (context, state) => const IdeasScreen(),
            ),
            GoRoute(
              path: '/account/notifications',
              builder: (context, state) => const NotificationsScreen(),
            ),
            GoRoute(
              path: '/account/changelog',
              builder: (context, state) => const ChangelogScreen(),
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
    return const AdaptiveScaffold(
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
