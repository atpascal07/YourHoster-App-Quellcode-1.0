import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/providers.dart';
import '../../core/utils/external.dart';
import '../../core/utils/formatters.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';

/// Server-Detail (`GET /servers/{id}` + `/status` alle 5 s + `/tools`
/// + `/history`) – 1:1 nach `serverScreen()` der Alt-App.
class ServerScreen extends ConsumerStatefulWidget {
  const ServerScreen({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ServerScreen> createState() => _ServerScreenState();
}

class _ServerScreenState extends ConsumerState<ServerScreen> {
  Map<String, dynamic>? _server;
  Map<String, dynamic>? _can;
  Map<String, dynamic>? _tools;
  Map<String, dynamic>? _status;
  Map<String, dynamic>? _history;
  int _historyHours = 24;
  bool _loading = true;
  Object? _error;
  bool _powerBusy = false;
  Timer? _poll;

  String get id => widget.serverId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final d = await api.get('/servers/$id');
      if (!mounted) return;
      setState(() {
        _server = d.data['server'] as Map<String, dynamic>?;
        _can = d.data['can'] as Map<String, dynamic>?;
        _loading = false;
      });
      // Werkzeuge (Minecraft-Tools etc.) – Fehler werden ignoriert
      // (die Alt-App entfernt den Block dann).
      api.get('/servers/$id/tools').then((tl) {
        if (mounted) setState(() => _tools = tl.data);
      }).catchError((Object _) {});
      _loadHistory(24);
      final s = _server;
      if (s != null && s['suspended'] == true) {
        // Status-Pille direkt setzen, kein Polling
      } else if (s != null && s['ready'] != true) {
        // installing …
      } else {
        _pollStatus();
        _poll?.cancel();
        _poll = Timer.periodic(const Duration(seconds: 5), (_) => _pollStatus());
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _pollStatus() async {
    if (!mounted) return;
    try {
      final st = await ref.read(apiClientProvider).get('/servers/$id/status');
      if (!mounted) return;
      setState(() => _status = st.data);
    } on ApiError catch (e) {
      if (!mounted) return;
      final cur = _status;
      if (e.status == 423) {
        setState(() => _status = {'state': 'suspended'});
      } else if (cur == null || cur['state'] == null) {
        setState(() => _status = {'state': 'offline'});
      }
    }
  }

  Future<void> _loadHistory(int hours) async {
    _historyHours = hours;
    try {
      final h = await ref
          .read(apiClientProvider)
          .get('/servers/$id/history?hours=$hours');
      if (mounted) setState(() => _history = h.data);
    } catch (_) {
      // Verlauf ist nice-to-have (Alt-App: stummer Fehler)
    }
  }

  Future<void> _power(String sig) async {
    if (sig == 'stop' &&
        !await confirmDlg(context, 'Server wirklich stoppen?',
            okLabel: 'Stoppen')) {
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() => _powerBusy = true);
    try {
      await ref
          .read(apiClientProvider)
          .post('/servers/$id/power', body: {'signal': sig});
      final msg = switch (sig) {
        'start' => 'Wird gestartet …',
        'restart' => 'Wird neu gestartet …',
        _ => 'Wird gestoppt …',
      };
      if (mounted) await showToast(context, msg);
      Timer(const Duration(milliseconds: 1200), _pollStatus);
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    } finally {
      Timer(const Duration(seconds: 2, milliseconds: 500), () {
        if (mounted) setState(() => _powerBusy = false);
      });
    }
  }

  void _go(String sub, String title) =>
      context.push('/services/server/$id/$sub', extra: _server?['name'] ?? title);

  Future<void> _rename() async {
    final r = await askDialog(
      context,
      title: 'Server umbenennen',
      fields: [
        AskField('name', 'Name', value: (_server?['name'] ?? '').toString()),
      ],
      button: 'Speichern',
      submit: (v) => ref
          .read(apiClientProvider)
          .put('/servers/$id/name', body: {'name': v['name']}),
    );
    if (r != null && mounted) _load();
  }

  Future<void> _reinstall() async {
    await askDialog(
      context,
      title: '„${_server?['name'] ?? ''}“ neu installieren?',
      text: 'Die Spieldateien werden ersetzt, eigene Dateien und Welten '
          'können verloren gehen. Mach vorher ein Backup.',
      danger: true,
      fields: const [AskField('current_password', 'Dein Passwort', type: 'password')],
      button: 'Neu installieren',
      submit: (v) => ref
          .read(apiClientProvider)
          .post('/servers/$id/reinstall', body: v),
    );
  }

  Future<void> _leave() async {
    final r = await askDialog(
      context,
      title: 'Server verlassen?',
      text: 'Du hast danach keinen Zugriff mehr, bis du wieder eingeladen wirst.',
      danger: true,
      fields: const [],
      button: 'Verlassen',
      submit: (v) => ref
          .read(apiClientProvider)
          .post('/servers/$id/leave', body: <String, dynamic>{}),
    );
    if (r != null && mounted) {
      context.go('/services');
    }
  }

  Future<void> _newWorld() async {
    await askDialog(
      context,
      title: 'Neue Welt erstellen?',
      text: 'Die aktuelle Welt (Overworld, Nether, End) wird gelöscht. '
          'Vorher wird ein Backup gemacht, wenn dein Paket Backups hat.',
      danger: true,
      fields: const [
        AskField('seed', 'Seed (leer = zufällig)'),
        AskField('current_password', 'Dein Passwort', type: 'password'),
      ],
      button: 'Neue Welt',
      submit: (v) => ref.read(apiClientProvider).post(
            '/servers/$id/world-reset',
            body: {
              'seed': (v['seed'] ?? '').isEmpty ? null : v['seed'],
              'current_password': v['current_password'],
              'backup': true,
            },
          ),
    );
  }

  // ---------------------------------------------------------------- UI

  Widget _powerBar() {
    final can = _can ?? const <String, dynamic>{};
    if (can['power'] != true) return const SizedBox.shrink();
    final st = (_status?['state'] ?? '').toString();
    final running = st == 'running' || st == 'starting';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Expanded(
            child: AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _powerBusy || running ? null : () => _power('start'),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.play_arrow, size: 18), const SizedBox(width: 6), const Text('Start')]),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AdaptiveButton.child(
              onPressed: _powerBusy ? null : () => _power('restart'),
              style: AdaptiveButtonStyle.glass,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.refresh, size: 18), const SizedBox(width: 6), const Text('Neustart')]),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _powerBusy ? null : () => _power('stop'),
              color: BrandColors.error,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.power_settings_new, size: 18),
                const SizedBox(width: 6),
                const Text('Stopp', style: TextStyle(color: Colors.white)),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _meter(String label, IconData icon, String value, String? sub,
      double? pct) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: BrandColors.muted),
              const SizedBox(width: 6),
              Text(label,
                  style: const TextStyle(fontSize: 13, color: BrandColors.muted)),
              const Spacer(),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          if (sub != null && sub.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2, left: 21),
              child: Text(sub,
                  style:
                      const TextStyle(fontSize: 12, color: BrandColors.muted)),
            ),
          if (pct != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (pct / 100).clamp(0.0, 1.0),
                minHeight: 6,
                color: pct > 85 ? BrandColors.warning : BrandColors.accent,
                backgroundColor: BrandColors.cardAlt,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _historySection() {
    final d = _history;
    final points = (d?['points'] as List?)?.whereType<Map>().toList() ?? const <Map>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(
          'Verlauf',
          trailing: Row(
            children: [
              for (final h in [6, 24, 48])
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: GestureDetector(
                    onTap: () => setState(() => _loadHistory(h)),
                    child: Text(
                      '$h h',
                      style: TextStyle(
                        fontWeight: _historyHours == h
                            ? FontWeight.w700
                            : FontWeight.w400,
                        color: _historyHours == h
                            ? BrandColors.accentText
                            : BrandColors.muted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        CardBox(
          child: points.length < 2
              ? const Text(
                  'Der Verlauf füllt sich in den nächsten Minuten.',
                  style: TextStyle(color: BrandColors.muted, fontSize: 13),
                )
              : Column(
                  children: [
                    _histLine('CPU', BrandColors.accent, points, 'cpu',
                        d?['cpu_limit'], (v) => '${_deNum(v)} %'),
                    _histLine('RAM', BrandColors.success, points, 'mem',
                        d?['memory_limit'], _mb),
                    _histLine('Spieler', BrandColors.warning, points,
                        'players', 0, (v) => _deNum(v)),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _histLine(String label, Color color, List<Map> points, String key,
      num? limit, String Function(num) fmt) {
    final pts = points
        .where((p) => p[key] is num)
        .map((p) => (t: (p['t'] as num?)?.toDouble() ?? 0, v: (p[key] as num).toDouble()))
        .toList();
    if (pts.length < 2) return const SizedBox.shrink();
    final last = pts.last.v;
    final peak = pts.map((p) => p.v).reduce((a, b) => a > b ? a : b);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700)),
              Text(
                '${fmt(last)} · Spitze ${fmt(peak)}',
                style: const TextStyle(fontSize: 12, color: BrandColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 64,
            width: double.infinity,
            child: CustomPaint(
              painter: _LineChartPainter(
                points: pts,
                color: color,
                maxVal: limit == null || limit <= 0 ? null : limit.toDouble(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _deNum(num v) {
    final d = v.toDouble();
    final s = d == d.roundToDouble() ? d.round().toString() : d.toString();
    return s.replaceAll('.', ',');
  }

  static String _mb(num v) {
    final d = v.toDouble();
    if (d >= 1024) {
      final g = (d / 1024);
      final s = g == g.roundToDouble()
          ? g.round().toString()
          : g.toStringAsFixed(1);
      return '${s.replaceAll('.', ',')} GB';
    }
    return '${d.round()} MB';
  }

  List<Widget> _manageRows() {
    final s = _server ?? const <String, dynamic>{};
    final can = _can ?? const <String, dynamic>{};
    final tools = _tools;
    final rows = <Widget>[];

    if (can['power'] == true) {
      rows.add(NavRow(
        icon: Icons.terminal_outlined,
        title: 'Live-Konsole',
        subtitle: 'Ausgabe live sehen, Befehle senden',
        onTap: () => _go('console', 'Konsole'),
      ));
    }
    // Tool-Zeilen (Minecraft usw.) – nur wenn /tools erfolgreich war
    if (tools != null) {
      if (tools['minecraft'] == true) {
        rows.add(NavRow(
          icon: Icons.person_outline,
          title: 'Spieler',
          subtitle: 'Whitelist, OP, Kick, Ban',
          onTap: () => _go('players', 'Spieler'),
        ));
      }
      final tcan = tools['can'] as Map<String, dynamic>?;
      if (tcan?['settings'] == true) {
        rows.add(NavRow(
          icon: Icons.schedule_outlined,
          title: 'Zeitpläne',
          subtitle: 'Auto-Neustart, Auto-Backup',
          onTap: () => _go('schedules', 'Zeitpläne'),
        ));
      }
      if (tools['minecraft'] == true && tcan?['settings'] == true) {
        rows.add(NavRow(
          icon: Icons.tune,
          title: 'Minecraft-Einstellungen',
          subtitle: 'Schwierigkeit, PvP, Spielmodus, MOTD …',
          onTap: () => _go('props', 'Einstellungen'),
        ));
      }
      if (tcan?['owner'] == true) {
        rows.add(NavRow(
          icon: Icons.layers_outlined,
          title: 'Version & Spiel',
          subtitle: tools['games'] == true
              ? 'Version wechseln, anderes Spiel'
              : 'Version wechseln',
          onTap: () => _go('version', 'Version & Spiel'),
        ));
      }
      if (tools['mods'] != null && tools['mods'] != false &&
          tcan?['settings'] == true) {
        rows.add(NavRow(
          icon: Icons.extension_outlined,
          title: tools['mods'] == 'plugin' ? 'Plugins' : 'Mods & Modpacks',
          subtitle: 'Suchen und mit einem Tipp installieren',
          onTap: () => _go('mods', 'Mods'),
        ));
      }
      if (tcan?['owner'] == true) {
        rows.add(NavRow(
          icon: Icons.language,
          title: 'Öffentliche Seite',
          subtitle: 'Serverseite, Serverliste, Status-Widget',
          onTap: () => _go('page', 'Öffentliche Seite'),
        ));
      }
      if (tools['minecraft'] == true && tcan?['owner'] == true) {
        rows.add(NavRow(
          icon: Icons.public_outlined,
          title: 'Neue Welt',
          subtitle: 'Welt zurücksetzen, optional mit Seed',
          onTap: _newWorld,
        ));
      }
    }
    if (can['backups'] == true) {
      rows.add(NavRow(
        icon: Icons.archive_outlined,
        title: 'Backups',
        subtitle: 'bis zu ${s['backups_limit'] ?? ''}',
        onTap: () => _go('backups', 'Backups'),
      ));
    }
    if (can['databases'] == true) {
      rows.add(NavRow(
        icon: Icons.storage_outlined,
        title: 'Datenbanken',
        subtitle: 'bis zu ${s['databases_limit'] ?? ''}',
        onTap: () => _go('databases', 'Datenbanken'),
      ));
    }
    final panelUrl = s['panel_url'];
    if (panelUrl != null && panelUrl.toString().isNotEmpty &&
        can['panel'] == true) {
      rows.add(NavRow(
        icon: Icons.terminal_outlined,
        title: 'Dateien & Live-Konsole',
        subtitle: 'im Game-Panel',
        onTap: () => openExternal(panelUrl.toString()),
      ));
    }
    if (can['settings'] == true) {
      rows.add(NavRow(
        icon: Icons.settings_outlined,
        title: 'Startparameter',
        subtitle: 'Version, Einstellungen des Spiels',
        onTap: () => _go('startup', 'Startparameter'),
      ));
      rows.add(NavRow(
        icon: Icons.drive_file_rename_outline,
        title: 'Umbenennen',
        onTap: _rename,
      ));
    }
    if (s['owner'] == true) {
      rows.add(NavRow(
        icon: Icons.person_outline,
        title: 'Mitglieder',
        subtitle: 'Freunde einladen und Rechte festlegen',
        onTap: () => _go('members', 'Mitglieder'),
      ));
    }
    rows.add(NavRow(
      icon: Icons.support_agent_outlined,
      title: 'Hilfe zu diesem Server',
      onTap: () => context.push('/soon/ticket-new', extra: id),
    ));
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _server == null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: '',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null && _server == null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: '',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }

    final s = _server ?? const <String, dynamic>{};
    final st = _status ?? const <String, dynamic>{};
    final stateKey = (st['state'] ??
            (s['suspended'] == true
                ? 'suspended'
                : s['ready'] != true
                    ? 'installing'
                    : 'unknown'))
        .toString();
    final addr = (st['address'] ?? '').toString();
    final players = st['players'] as Map<String, dynamic>?;
    final cpu = st['cpu'] as Map<String, dynamic>?;
    final mem = st['memory'] as Map<String, dynamic>?;
    final disk = st['disk'] as Map<String, dynamic>?;
    final net = st['net'] as Map<String, dynamic>?;

    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: '',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 28, hasTabBar: true),
          children: [
            Text(
              (s['name'] ?? '').toString(),
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800, fontSize: 28),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                StatePill.ofState(stateKey),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    [
                      s['game'],
                      s['location'],
                    ].whereType<String>().join(' · '),
                    style: Theme.of(context).textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _powerBar(),
            if (addr.isNotEmpty)
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Serveradresse',
                        style: TextStyle(
                            fontSize: 12,
                            color: BrandColors.muted,
                            letterSpacing: .3)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            addr,
                            style: const TextStyle(
                                fontFamily: 'monospace', fontSize: 15),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Kopieren',
                          onPressed: () async {
                            await Clipboard.setData(
                                ClipboardData(text: addr));
                            if (context.mounted) {
                              await showToast(context, 'Kopiert');
                            }
                          },
                          icon: const Icon(Icons.copy, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Spieler geben diese Adresse im Spiel ein.',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            if (cpu != null && mem != null && disk != null) ...[
              _meter(
                'CPU',
                Icons.memory,
                '${_statusNum(cpu['used'])} %',
                cpu['limit'] != null
                    ? 'von ${_statusNum((cpu['limit'] as num) / 100)} vCores'
                    : 'ohne Limit',
                cpu['limit'] != null
                    ? ((cpu['used'] as num).toDouble() /
                            (cpu['limit'] as num).toDouble() *
                            100)
                    : 0,
              ),
              _meter(
                'RAM',
                Icons.sd_storage_outlined,
                formatBytes((mem['used'] as num?) ?? 0),
                mem['limit'] != null
                    ? 'von ${formatBytes(mem['limit'] as num)}'
                    : null,
                mem['limit'] != null
                    ? ((mem['used'] as num).toDouble() /
                            (mem['limit'] as num).toDouble() *
                            100)
                    : 0,
              ),
              _meter(
                'Speicher',
                Icons.storage,
                formatBytes((disk['used'] as num?) ?? 0),
                disk['limit'] != null
                    ? 'von ${formatBytes(disk['limit'] as num)}'
                    : null,
                disk['limit'] != null
                    ? ((disk['used'] as num).toDouble() /
                            (disk['limit'] as num).toDouble() *
                            100)
                    : 0,
              ),
              _meter(
                'Laufzeit',
                Icons.schedule,
                st['state'] == 'running'
                    ? formatUptime((st['uptime'] as num?) ?? 0)
                    : '–',
                net == null
                    ? null
                    : '↓ ${formatBytes((net['rx'] as num?) ?? 0)}'
                        '  ↑ ${formatBytes((net['tx'] as num?) ?? 0)}',
                null,
              ),
            ],
            if (players != null) ...[
              CardBox(
                child: Column(
                  children: [
                    const Text('Spieler online',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    const SizedBox(height: 4),
                    Text(
                      '${players['online'] ?? 0} / ${players['max'] ?? 0}',
                      style: const TextStyle(
                          fontSize: 26, fontWeight: FontWeight.w800),
                    ),
                    if (((players['names'] as List?) ?? const []).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          (players['names'] as List).join(', '),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 12, color: BrandColors.muted),
                        ),
                      ),
                    if (players['motd'] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          players['motd'].toString(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 12, color: BrandColors.muted),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
            ],
            _historySection(),
            const SectionTitle('Verwalten'),
            CardBox(
              padding: EdgeInsets.zero,
              child: Column(children: _manageRows()),
            ),
            const SizedBox(height: 14),
            CardBox(
              padding: EdgeInsets.zero,
              child: s['owner'] == true
                  ? NavRow(
                      icon: Icons.refresh,
                      title: 'Neu installieren',
                      subtitle: 'Spieldateien werden ersetzt',
                      danger: true,
                      onTap: _reinstall,
                    )
                  : NavRow(
                      icon: Icons.logout,
                      title: 'Server verlassen',
                      subtitle: 'Gehört ${s['owner_name'] ?? ''}',
                      danger: true,
                      onTap: _leave,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  static String _statusNum(num v) {
    final d = v.toDouble();
    return d == d.roundToDouble()
        ? d.round().toString()
        : d.toStringAsFixed(1).replaceAll('.', ',');
  }
}

/// Flächenlinien-Chart wie das SVG der Alt-App (CPU/RAM/Spieler).
class _LineChartPainter extends CustomPainter {
  _LineChartPainter({
    required this.points,
    required this.color,
    this.maxVal,
  });

  final List<({double t, double v})> points;
  final Color color;
  final double? maxVal;

  @override
  void paint(Canvas canvas, Size size) {
    final t0 = points.first.t;
    final t1 = points.last.t > t0 ? points.last.t : t0 + 1;
    final top = [
      maxVal ?? 0,
      ...points.map((p) => p.v),
    ].reduce((a, b) => a > b ? a : b);
    final topSafe = top <= 0 ? 1.0 : top;

    final xy = points
        .map((p) => Offset(
              (p.t - t0) / (t1 - t0) * size.width,
              size.height - 3 - p.v / topSafe * (size.height - 6),
            ))
        .toList();

    final line = Path()..moveTo(xy.first.dx, xy.first.dy);
    for (final o in xy.skip(1)) {
      line.lineTo(o.dx, o.dy);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      area,
      Paint()
        ..color = color.withValues(alpha: .15)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_LineChartPainter old) =>
      old.points != points || old.color != color || old.maxVal != maxVal;
}
