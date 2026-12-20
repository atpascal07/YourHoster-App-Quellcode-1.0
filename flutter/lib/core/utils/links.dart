import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config.dart';
import '../providers.dart';
import 'external.dart';

/// `POST /handoff {path}` → `{url}` im Browser öffnen.
///
/// Identisch zu `openPanel()` der Alt-App (app.js:137): genutzt für
/// Panel-Seiten, die keine App-Entsprechung haben (z. B. /admin).
Future<void> openPanel(WidgetRef ref, String path) async {
  try {
    final api = ref.read(apiClientProvider);
    final res = await api.post('/handoff', body: <String, dynamic>{'path': path});
    final url = res.data['url'];
    if (url is String && url.isNotEmpty) await openExternal(url);
  } catch (_) {
    // Alt-App: toast(e.message) – Meldung optional, kein Crash.
  }
}

/// `openLink()` der Alt-App (app.js:1740): Panel-Notification-Links
/// öffnen die passende App-Seite; unbekannte Panel-Pfade gehen über
/// /handoff, fremde Origin direkt im Browser.
void openPanelLink(BuildContext context, WidgetRef ref, String? raw) {
  if (raw == null || raw.isEmpty) return;
  final api = ref.read(apiClientProvider);
  final origin = webOriginOf(api.baseUrl);

  late final String path;
  if (raw.startsWith('http://') || raw.startsWith('https://')) {
    final uri = Uri.tryParse(raw);
    if (uri == null) return;
    final base = Uri.tryParse(origin);
    if (base == null || uri.origin != base.origin) {
      openExternal(raw);
      return;
    }
    path = uri.path;
  } else {
    path = raw;
  }

  final ticket = RegExp(r'^/tickets/(\d+)').firstMatch(path);
  if (ticket != null) {
    context.push('/support/ticket/${ticket.group(1)}');
    return;
  }
  final server =
      RegExp(r'^/servers/([0-9a-z]{26})', caseSensitive: false).firstMatch(path);
  if (server != null) {
    context.push('/services/server/${server.group(1)}');
    return;
  }
  if (path.startsWith('/tickets')) {
    context.go('/support');
  } else if (path.startsWith('/servers')) {
    context.go('/services');
  } else if (path.startsWith('/billing') || path.startsWith('/checkout')) {
    context.go('/billing');
  } else if (path.startsWith('/dashboard')) {
    context.go('/');
  } else if (path.startsWith('/security')) {
    context.push('/account/security');
  } else if (path.startsWith('/account/api')) {
    context.push('/account/tokens');
  } else if (path.startsWith('/account')) {
    context.push('/account/profile');
  } else if (path.startsWith('/order')) {
    context.push('/soon/shop');
  } else if (path.startsWith('/changelog')) {
    context.push('/account/changelog');
  } else if (path.startsWith('/ideen')) {
    context.push('/account/ideas');
  } else if (path.startsWith('/guthaben')) {
    context.push('/billing/wallet');
  } else if (path.startsWith('/hilfe')) {
    context.push('/support/help');
  } else {
    openPanel(ref, path);
  }
}

/// `go(to)` der Alt-App (app.js:391): Hinweis-Ziele der Übersicht.
/// `web:`-Präfix → Panel-Handoff; deutsche Tab-Pfade → App-Tabs.
void goHintTarget(BuildContext context, WidgetRef ref, String? to) {
  if (to == null || to.isEmpty) return;
  if (to.startsWith('web:')) {
    openPanel(ref, to.substring(4));
    return;
  }
  switch (to) {
    case '/sicherheit':
      context.push('/account/security');
    case '/finanzen':
      context.go('/billing');
    case '/support':
      context.go('/support');
    case '/dienste':
      context.go('/services');
    default:
      break;
  }
}
