import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/providers.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';

/// Tab „Dienste“ – Serverliste inkl. laufender Einrichtungen und
/// geteilten Servern (`GET /servers`), Status je Server via
/// `GET /servers/{id}/status` (wie `servicesScreen` der Alt-App).
class ServicesScreen extends ConsumerStatefulWidget {
  const ServicesScreen({super.key});

  @override
  ConsumerState<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends ConsumerState<ServicesScreen> {
  List<dynamic> _pending = const [];
  List<dynamic> _servers = const [];
  List<dynamic> _shared = const [];

  /// Anzeigetext+Farbe je Server (aus /status), wie `data-state`.
  final Map<String, ({String label, Color color})> _rowStates = {};

  bool _loading = true;
  Object? _error;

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
      final d =
          await ref.read(apiClientProvider).get('/servers');
      if (!mounted) return;
      setState(() {
        _pending = (d.data['pending'] as List?) ?? const [];
        _servers = (d.data['servers'] as List?) ?? const [];
        _shared = (d.data['shared'] as List?) ?? const [];
        _loading = false;
      });
      _refreshStatuses();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  /// Status-Labels nachladen (nur ready & nicht pausierte Server),
  /// exakt wie `bindServers()` der Alt-App.
  Future<void> _refreshStatuses() async {
    final api = ref.read(apiClientProvider);
    for (final s in [..._servers, ..._shared]) {
      if (s is! Map) continue;
      final id = (s['id'] ?? '').toString();
      if (id.isEmpty) continue;
      if (s['ready'] != true || s['suspended'] == true) continue;
      try {
        final st = await api.get('/servers/$id/status');
        if (!mounted) return;
        final state = (st.data['state'] ?? 'unknown').toString();
        setState(() {
          _rowStates[id] = (
            label: kServerStates[state] ?? state,
            color: serverStateColor(state),
          );
        });
      } on ApiError catch (e) {
        if (!mounted) return;
        setState(() {
          _rowStates[id] = (
            label: e.offline ? 'Keine Verbindung' : 'Nicht erreichbar',
            color: BrandColors.error,
          );
        });
      }
    }
  }

  Widget _serverRow(Map s) {
    final id = (s['id'] ?? '').toString();
    final meta = [
      s['game'],
      s['plan'],
      s['owner_name'] != null ? 'von ${s['owner_name']}' : null,
    ].whereType<String>().join(' · ');
    final fallbackState = s['suspended'] == true
        ? 'suspended'
        : s['ready'] == true
            ? 'unknown'
            : 'installing';
    final row = _rowStates[id] ??
        (
          label: kServerStates[fallbackState]!,
          color: serverStateColor(fallbackState),
        );
    return ListTile(
      leading: const Icon(Icons.dns_outlined),
      title: Text(
        (s['name'] ?? '').toString(),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (meta.isNotEmpty)
            Text(meta, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration:
                    BoxDecoration(color: row.color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                row.label,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: row.color, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        if (id.isEmpty) return;
        HapticFeedback.lightImpact();
        context.push('/services/server/$id', extra: (s['name'] ?? '').toString());
      },
    );
  }

  Widget _pendingRow(Map p) {
    final failed = p['status'] == 'failed';
    return ListTile(
      leading: Icon(
        failed ? Icons.cancel_outlined : Icons.refresh,
        color: failed ? BrandColors.error : BrandColors.warning,
      ),
      title: Text((p['name'] ?? '').toString()),
      subtitle: Text(
        failed
            ? 'Einrichtung fehlgeschlagen, unser Team kümmert sich'
            : 'Wird gerade eingerichtet …',
        style: TextStyle(
            color:
                failed ? BrandColors.error : BrandColors.warning),
      ),
    );
  }

  void _order() => context.push('/soon/shop');

  @override
  Widget build(BuildContext context) {
    if (_loading && _servers.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _servers.isEmpty) {
      return FailureView(error: _error, retry: _load);
    }

    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: '',
            actions: [
              AdaptiveAppBarAction(
                iosSymbol: 'plus.circle',
                icon: Icons.add_circle_outline,
                onPressed: _order, label: 'Server bestellen',
              ),
            ],
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text(
              'Dienste',
              style: Theme.of(context)
                  .textTheme
                  .headlineLarge
                  ?.copyWith(fontWeight: FontWeight.w800, fontSize: 32),
            ),
            Text(
              'Deine Gameserver',
              style: Theme.of(context)
                  .textTheme
                  .bodyLarge
                  ?.copyWith(color: BrandColors.muted),
            ),
            const SizedBox(height: 14),
            if (_pending.isNotEmpty)
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [for (final p in _pending) _pendingRow(p as Map)],
                ),
              ),
            if (_pending.isNotEmpty) const SizedBox(height: 10),
            CardBox(
              padding: EdgeInsets.zero,
              child: _servers.isEmpty
                  ? const EmptyBox(
                      icon: Icons.dns_outlined,
                      text: 'Du hast noch keinen Server.',
                    )
                  : Column(
                      children: [
                        for (final s in _servers) _serverRow(s as Map),
                      ],
                    ),
            ),
            if (_servers.isEmpty) ...[
              const SizedBox(height: 12),
              AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _order,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.rocket_launch_outlined, size: 18), const SizedBox(width: 6), const Text('Server bestellen')]),
            ),
            ],
            if (_shared.isNotEmpty) ...[
              const SectionTitle('Mit dir geteilt'),
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [for (final s in _shared) _serverRow(s as Map)],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
