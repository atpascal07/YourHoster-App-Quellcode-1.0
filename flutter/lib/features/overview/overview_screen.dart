import 'package:material_ui/material_ui.dart'; // ignore: deprecated_member_use
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/providers.dart';
import '../../design/shared/app_colors.dart';

/// Übersicht (Phase 3: Kern-Informationen – Begrüßung, Monatlich,
/// Serverliste mit Status. Hinweise/Welcome/Status/News folgen in Phase 4
/// mit vollständigem Screen-Migration).
class OverviewScreen extends ConsumerStatefulWidget {
  const OverviewScreen({super.key});

  @override
  ConsumerState<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends ConsumerState<OverviewScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;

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
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.tonal(onPressed: _load, child: const Text('Nochmal versuchen')),
            ],
          ),
        ),
      );
    }

    final d = _data ?? const <String, dynamic>{};
    final greeting = (d['greeting'] ?? '') as String;
    final monthly = (d['monthly'] ?? '') as String;
    final servers = (d['servers'] as List?)?.whereType<Map>() ?? const [];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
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
            ],
          ),
          const SizedBox(height: 16),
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
          const SizedBox(height: 8),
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
                  for (final s in servers) _ServerRow(server: s),
                ],
              ),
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
  const _ServerRow({required this.server});

  final Map server;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = (server['name'] ?? '') as String;
    final meta = [
      server['game'],
      server['plan'],
      server['owner_name'] != null ? 'von ${server['owner_name']}' : null,
    ].whereType<String>().join(' · ');

    // Status-Pill-Logik identisch zu serverList() der Alt-App.
    final suspended = server['suspended'] == true;
    final ready = server['ready'] == true;
    final (label, color) = suspended
        ? ('Pausiert', BrandColors.warning)
        : ready
            ? ('…', BrandColors.muted)
            : ('Wird installiert …', BrandColors.info);

    return ListTile(
      dense: false,
      leading: const Icon(Icons.dns_outlined),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (meta.isNotEmpty)
            Text(meta, style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(label,
                  style: theme.textTheme.bodySmall?.copyWith(color: color)),
            ],
          ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        // Server-Detail kommt in Phase 4 (push-Stack wie Alt-App).
      },
    );
  }
}
