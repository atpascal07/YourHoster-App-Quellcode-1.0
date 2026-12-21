import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/providers.dart';
import '../../core/utils/external.dart';
import '../../core/utils/links.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';

/// Übersicht – vollständige Migration von overviewScreen() (app.js:336).
///
/// Begrüßung, Glocke mit Unread-Punkt, Welcome-Karte (Erste Schritte),
/// Hinweise, Neuigkeiten, Monatlich, Serverliste mit Live-Status
/// (`GET /servers/{id}/status` je lauffähigem Server).
class OverviewScreen extends ConsumerStatefulWidget {
  const OverviewScreen({super.key});

  @override
  ConsumerState<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends ConsumerState<OverviewScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;

  /// Live-Status je Server (wie bindServers() der Alt-App).
  final Map<String, String> _states = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiClientProvider).get('/overview');
      if (!mounted) return;
      setState(() {
        _data = res.data;
        _loading = false;
      });
      _loadStates();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  /// Identisch zu bindServers(): Status nur für ready && !suspended,
  /// Fehler → „Nicht erreichbar" bzw. „Keine Verbindung".
  Future<void> _loadStates() async {
    final d = _data ?? const <String, dynamic>{};
    final servers = (d['servers'] as List?)?.whereType<Map>() ?? const [];
    final api = ref.read(apiClientProvider);
    for (final s in servers) {
      final id = '${s['id'] ?? ''}';
      if (id.isEmpty) continue;
      if (s['suspended'] == true) {
        _states[id] = 'suspended';
        continue;
      }
      if (s['ready'] != true) {
        _states[id] = 'installing';
        continue;
      }
      _states[id] = 'unknown';
      try {
        final st = await api.get('/servers/$id/status');
        if (!mounted) return;
        setState(() {
          _states[id] = '${st.data['state']}';
        });
      } on ApiError catch (e) {
        if (!mounted) return;
        setState(() {
          _states[id] = e.offline ? 'err-conn' : 'err-host';
        });
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _hideWelcome() async {
    try {
      await ref
          .read(apiClientProvider)
          .post('/welcome/done', body: <String, dynamic>{});
      await _load();
    } on ApiError catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _data == null) {
      return FailureView(
        error: ApiError(_error!),
        retry: _load,
      );
    }

    final d = _data ?? const <String, dynamic>{};
    final greeting = (d['greeting'] ?? '') as String;
    final monthly = (d['monthly'] ?? '') as String;
    final unread = d['unread'] == true;
    final servers = (d['servers'] as List?)?.whereType<Map>() ?? const [];
    final welcome = d['welcome'] as Map?;
    final hints = (d['hints'] as List?)?.whereType<Map>().toList() ?? const <Map>[];
    final news = d['news'] as Map?;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: glassListPadding(context, top: 8, bottom: 24, hasTabBar: true),
        children: [
          // Kopf: Titel + Begrüßung + Glocke (Mitteilungen, Unread-Punkt).
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Übersicht',
                      style: theme.textTheme.headlineLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 32,
                      ),
                    ),
                    if (greeting.isNotEmpty)
                      Text(
                        greeting,
                        style: theme.textTheme.bodyLarge
                            ?.copyWith(color: BrandColors.muted),
                      ),
                  ],
                ),
              ),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton.filledTonal(
                    onPressed: () => context.push('/account/notifications'),
                    icon: const Icon(Icons.notifications_outlined),
                    tooltip: 'Mitteilungen',
                  ),
                  if (unread)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          color: BrandColors.error,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Welcome-Karte „Erste Schritte" (app.js:341).
          if (welcome != null) _WelcomeCard(welcome: welcome, onHide: _hideWelcome),
          if (welcome != null) const SizedBox(height: 8),

          // Hinweise (app.js:351) – oder „Alles in Ordnung".
          if (hints.isNotEmpty)
            _HintsCard(hints: hints)
          else
            _Card(
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: BrandColors.success.withValues(alpha: .15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check, color: BrandColors.success),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Alles in Ordnung',
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        Text('Keine offenen Punkte.',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: BrandColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),

          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Monatlich',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(color: BrandColors.muted)),
                const SizedBox(height: 4),
                Text(
                  monthly,
                  style: theme.textTheme.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),

          // Neuigkeiten (app.js:384).
          if (news != null) ...[
            const SizedBox(height: 16),
            Text('Neuigkeiten',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _Card(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.newspaper_outlined),
                title: Text('${news['title'] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  [
                    if ('${news['version'] ?? ''}'.isNotEmpty)
                      'Version ${news['version']}',
                    '${news['date'] ?? ''}',
                  ].where((x) => x.isNotEmpty).join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/account/changelog'),
              ),
            ),
          ],

          const SizedBox(height: 16),
          Text('Deine Server',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (servers.isEmpty)
            _Card(
              child: Text(
                'Du hast noch keinen Server. Bestell dir deinen ersten!',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: BrandColors.muted),
              ),
            )
          else
            _Card(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final s in servers)
                    _ServerRow(
                      server: s,
                      state: _states['${s['id']}'],
                      onTap: () =>
                          context.push('/services/server/${s['id']}'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Welcome-Karte: Fortschritt + Schritte + Ausblenden (POST /welcome/done).
class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({required this.welcome, required this.onHide});

  final Map welcome;
  final Future<void> Function() onHide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = (welcome['done'] as num?)?.toInt() ?? 0;
    final total = (welcome['total'] as num?)?.toInt() ?? 1;
    final steps = (welcome['steps'] as List?)?.whereType<Map>().toList() ?? const <Map>[];
    final progress = total == 0 ? 0.0 : (done / total).clamp(0.0, 1.0);

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: BrandColors.info.withValues(alpha: .15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.star, color: BrandColors.info, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Erste Schritte',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    Text('$done von $total erledigt',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: BrandColors.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 132),
                child: AdaptiveButton(
                  onPressed: onHide,
                  label: 'Ausblenden',
                  style: AdaptiveButtonStyle.glass,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: progress, minHeight: 8),
          ),
          const SizedBox(height: 8),
          for (final st in steps)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              enabled: st['done'] != true,
              leading: Icon(
                st['done'] == true ? Icons.check_circle : Icons.radio_button_unchecked,
                color: st['done'] == true
                    ? BrandColors.success
                    : BrandColors.muted,
                size: 20,
              ),
              title: Text(
                '${st['label'] ?? ''}',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  decoration: st['done'] == true
                      ? TextDecoration.lineThrough
                      : null,
                  color: st['done'] == true ? BrandColors.muted : null,
                ),
              ),
              onTap: st['done'] == true
                  ? null
                  : () => _stepGo(context, st),
            ),
        ],
      ),
    );
  }

  /// stepGo() der Alt-App (app.js:347).
  void _stepGo(BuildContext context, Map st) {
    switch (st['key']) {
      case 'email':
        context.push('/account/profile');
      case 'server':
        context.push('/soon/shop');
      case '2fa':
        context.push('/account/security');
      case 'page':
        context.go('/services');
      case 'discord':
        final url = st['url'];
        if (url is String && url.isNotEmpty) openExternal(url);
    }
  }
}

/// Hinweis-Liste; Klick → go(h.to) inkl. `web:`-Handoff.
class _HintsCard extends ConsumerWidget {
  const _HintsCard({required this.hints});

  final List<Map> hints;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final bad = hints.any((h) => h['level'] == 'error');
    return _Card(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: (bad ? BrandColors.error : BrandColors.info)
                        .withValues(alpha: .15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    bad ? Icons.priority_high : Icons.info_outline,
                    color: bad ? BrandColors.error : BrandColors.info,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hints.length == 1
                            ? '1 Hinweis'
                            : '${hints.length} Hinweise',
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text('Bitte prüfe die folgenden Punkte.',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: BrandColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (final h in hints)
            ListTile(
              dense: true,
              leading: Icon(
                switch (h['level']) {
                  'error' => Icons.error_outline,
                  'warning' => Icons.warning_amber_outlined,
                  _ => Icons.info_outline,
                },
                color: switch (h['level']) {
                  'error' => BrandColors.error,
                  'warning' => BrandColors.warning,
                  _ => BrandColors.info,
                },
                size: 20,
              ),
              title: Text('${h['text'] ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              trailing: const Icon(Icons.chevron_right, size: 20),
              onTap: () => goHintTarget(context, ref, '${h['to'] ?? ''}'),
            ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? BrandColors.card : Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: child,
    );
  }
}

class _ServerRow extends StatelessWidget {
  const _ServerRow({required this.server, this.state, required this.onTap});

  final Map server;
  final String? state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = (server['name'] ?? '') as String;
    final meta = [
      server['game'],
      server['plan'],
      server['owner_name'] != null ? 'von ${server['owner_name']}' : null,
    ].whereType<String>().join(' · ');
    return ListTile(
      leading: const Icon(Icons.dns_outlined),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (meta.isNotEmpty)
            Text(meta, style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          _statePill(state),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// StatePill wie serverList()/bindServers() der Alt-App – inkl.
/// Fehlerlabels „Keine Verbindung" / „Nicht erreichbar".
StatePill _statePill(String? key) {
  return switch (key) {
    null || '' => StatePill(label: '…', color: BrandColors.muted),
    'err-conn' =>
      StatePill(label: 'Keine Verbindung', color: BrandColors.error),
    'err-host' =>
      StatePill(label: 'Nicht erreichbar', color: BrandColors.error),
    _ => StatePill.ofState(key),
  };
}
