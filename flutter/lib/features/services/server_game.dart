import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/providers.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';
import 'server_files.dart' show ServerSubScreen;

// ---------------------------------------------------------------------------
// Spieler – `GET/POST /servers/{id}/players` + `/status`
// ---------------------------------------------------------------------------
class PlayersScreen extends ServerSubScreen {
  const PlayersScreen({super.key, required super.serverId, super.serverName});

  @override
  ConsumerState<PlayersScreen> createState() => _PlayersScreenState();
}

class _PlayersScreenState extends ConsumerState<PlayersScreen> {
  Map<String, dynamic> _d = const {};
  Map<String, dynamic> _st = const {};
  bool _loading = true;
  Object? _error;

  String get id => widget.serverId;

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
      final api = ref.read(apiClientProvider);
      final d = await api.get('/servers/$id/players');
      Map<String, dynamic> st = const {};
      try {
        st = (await api.get('/servers/$id/status')).data;
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _d = d.data;
        _st = st;
        _loading = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _act(String action, String? name,
      {Map<String, dynamic> extra = const {}}) async {
    try {
      final r = await ref.read(apiClientProvider).post(
            '/servers/$id/players',
            body: {'action': action, 'name': name, ...extra},
          );
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'OK').toString());
      Future.delayed(const Duration(milliseconds: 1500), _load);
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  Future<void> _manage() async {
    final r = await askDialog(
      context,
      title: 'Spieler verwalten',
      fields: const [
        AskField('name', 'Minecraft-Name'),
        AskField('action', 'Aktion',
            type: 'select',
            value: 'whitelist_add',
            options: {
              'whitelist_add': 'Auf die Whitelist',
              'op': 'Zum Operator machen',
              'kick': 'Kicken',
              'ban': 'Bannen',
              'pardon': 'Entbannen',
            }),
      ],
      button: 'Ausführen',
      submit: (v) => ref.read(apiClientProvider).post(
            '/servers/$id/players',
            body: {
              'action': v['action'],
              'name': (v['name'] ?? '').toString().trim(),
            },
          ),
    );
    if (r != null) {
      Future.delayed(const Duration(milliseconds: 1500), _load);
    }
  }

  Widget _group(String title, List names, String? action, String label) {
    final can = _d['can'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title,
            trailing: Text('${names.length}',
                style: TextStyle(color: BrandColors.muted))),
        CardBox(
          padding: EdgeInsets.zero,
          child: names.isEmpty
              ? ListTile(
                  title: Text('Niemand',
                      style: TextStyle(color: BrandColors.muted)),
                )
              : Column(
                  children: [
                    for (final n in names)
                      ListTile(
                        leading: const Icon(Icons.person_outline, size: 20),
                        title: Text('$n'),
                        trailing: (can && action != null)
                            ? AdaptiveButton.child(
              onPressed: () => _act(action, '$n'),
              style: AdaptiveButtonStyle.glass,
              minSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
              child: Text(label),
            )
                            : null,
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Spieler',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Spieler',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final players = _st['players'] as Map<String, dynamic>?;
    final online = ((players?['names'] as List?) ?? const []).toList();
    final can = _d['can'] == true;
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Spieler',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Funktioniert, solange der Server läuft.',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            if (players != null)
              CardBox(
                child: Column(
                  children: [
                    Text('Online',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    Text(
                      '${players['online'] ?? 0} / ${players['max'] ?? 0}',
                      style: const TextStyle(
                          fontSize: 26, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            if (can) ...[
              const SizedBox(height: 12),
              AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _manage,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.add, size: 18), const SizedBox(width: 6), const Text('Spieler verwalten')]),
            ),
              const SizedBox(height: 8),
              CardBox(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: SwitchListTile(
                  title: const Text('Whitelist an'),
                  subtitle: Text('Nur eingetragene Spieler können joinen',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted)),
                  value: _d['whitelist_on'] == true,
                  onChanged: (v) =>
                      _act(v ? 'whitelist_on' : 'whitelist_off', null),
                ),
              ),
            ],
            if (online.isNotEmpty)
              _group('Gerade online', online, 'kick', 'Kicken'),
            _group('Whitelist', ((_d['whitelist'] as List?) ?? const []),
                'whitelist_remove', 'Entfernen'),
            _group(
                'Operatoren', ((_d['ops'] as List?) ?? const []), 'deop',
                'Entfernen'),
            _group(
                'Gebannt', ((_d['banned'] as List?) ?? const []), 'pardon',
                'Entbannen'),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Zeitpläne – `GET/POST/DELETE /servers/{id}/schedules`, toggle
// ---------------------------------------------------------------------------
class SchedulesScreen extends ServerSubScreen {
  const SchedulesScreen(
      {super.key, required super.serverId, super.serverName, this.minecraft});

  final bool? minecraft;

  @override
  ConsumerState<SchedulesScreen> createState() => _SchedulesScreenState();
}

class _SchedulesScreenState extends ConsumerState<SchedulesScreen> {
  List<dynamic> _items = const [];
  bool _loading = true;
  Object? _error;

  String get id => widget.serverId;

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
          await ref.read(apiClientProvider).get('/servers/$id/schedules');
      if (!mounted) return;
      setState(() {
        _items = (d.data['items'] as List?) ?? const [];
        _loading = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _create() async {
    final r = await askDialog(
      context,
      title: 'Neuer Zeitplan',
      fields: [
        const AskField('type', 'Was',
            type: 'select',
            value: 'restart',
            options: {
              'restart': 'Neustart',
              'backup': 'Backup',
              'start': 'Starten',
              'stop': 'Stoppen',
              'command': 'Befehl ausführen',
            }),
        const AskField('command', 'Befehl (nur bei „Befehl ausführen“)'),
        const AskField('time', 'Uhrzeit (HH:MM)', value: '04:00'),
        const AskField('day', 'Wann',
            type: 'select',
            value: '*',
            options: {
              '*': 'Jeden Tag',
              '1': 'Montags',
              '2': 'Dienstags',
              '3': 'Mittwochs',
              '4': 'Donnerstags',
              '5': 'Freitags',
              '6': 'Samstags',
              '0': 'Sonntags',
            }),
        if (widget.minecraft == true)
          const AskField('warn', 'Spieler 1 Minute vorher im Chat warnen',
              type: 'select',
              value: '1',
              options: {'1': 'Ja', '0': 'Nein'}),
      ],
      button: 'Speichern',
      submit: (v) => ref.read(apiClientProvider).post(
            '/servers/$id/schedules',
            body: {
              'type': v['type'],
              'command':
                  ((v['command'] ?? '') as String).isEmpty ? null : v['command'],
              'time': v['time'],
              'day': v['day'],
              'warn': v['warn'] == '1',
            },
          ),
    );
    if (r != null) _load();
  }

  void _openItem(Map x) {
    final sid = (x['id'] as num?)?.toInt();
    showActionsSheet(
      context,
      title: (x['name'] ?? '').toString(),
      subtitle: [
        (x['when'] ?? '').toString(),
        ((x['tasks'] as List?) ?? const []).join(' → '),
      ].join('\n'),
      actions: [
        SheetAction(
          icon: Icons.pause_circle_outline,
          label: x['active'] == true ? 'Pausieren' : 'Wieder aktivieren',
          onTap: () async {
            try {
              final r = await ref.read(apiClientProvider).post(
                  '/servers/$id/schedules/$sid/toggle',
                  body: <String, dynamic>{});
              final msg = r.data['message'];
              if (mounted) {
                await showToast(context, (msg ?? 'OK').toString());
              }
              _load();
            } on ApiError catch (e) {
              if (mounted) await showToast(context, e.message, error: true);
            }
          },
        ),
        SheetAction(
          icon: Icons.delete_outline,
          label: 'Löschen',
          danger: true,
          onTap: () async {
            try {
              final r = await ref.read(apiClientProvider)
                  .delete('/servers/$id/schedules/$sid');
              final msg = r.data['message'];
              if (mounted) {
                await showToast(context, (msg ?? 'Gelöscht').toString());
              }
              _load();
            } on ApiError catch (e) {
              if (mounted) await showToast(context, e.message, error: true);
            }
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Zeitpläne',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Zeitpläne',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Zeitpläne',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Was der Server automatisch macht.',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 14),
            AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _create,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.add, size: 18), const SizedBox(width: 6), const Text('Zeitplan hinzufügen')]),
            ),
            const SizedBox(height: 14),
            if (_items.isEmpty)
              const EmptyBox(
                  icon: Icons.schedule_outlined,
                  text: 'Noch keine Zeitpläne. Ein nächtlicher Neustart '
                      'hält die meisten Server schnell.')
            else
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final raw in _items)
                      Builder(builder: (context) {
                        final x = raw as Map;
                        final active = x['active'] == true;
                        return ListTile(
                          leading: Icon(Icons.schedule,
                              color:
                                  active ? null : BrandColors.muted),
                          title: Text((x['name'] ?? '').toString()),
                          subtitle: Text(
                            [
                              (x['when'] ?? '').toString(),
                              if ((x['next'] ?? '').toString().isNotEmpty)
                                'nächste: ${x['next']}',
                              if (!active) 'pausiert',
                            ].join(' · '),
                            style: TextStyle(
                                fontSize: 12, color: BrandColors.muted),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _openItem(x),
                        );
                      }),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Minecraft-Einstellungen – `GET/PUT /servers/{id}/properties`
// ---------------------------------------------------------------------------
class PropertiesScreen extends ServerSubScreen {
  const PropertiesScreen(
      {super.key, required super.serverId, super.serverName});

  @override
  ConsumerState<PropertiesScreen> createState() => _PropertiesScreenState();
}

class _PropertiesScreenState extends ConsumerState<PropertiesScreen> {
  List<dynamic> _fields = const [];
  final Map<String, dynamic> _values = {};
  bool _loading = true;
  bool _saving = false;
  Object? _error;

  String get id => widget.serverId;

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
          await ref.read(apiClientProvider).get('/servers/$id/properties');
      if (!mounted) return;
      setState(() {
        _fields = (d.data['fields'] as List?) ?? const [];
        for (final f in _fields) {
          _values[f['key']] = f['value'];
        }
        _loading = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final r = await ref.read(apiClientProvider).put(
            '/servers/$id/properties',
            body: {'values': _values},
          );
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'Gespeichert').toString());
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Minecraft-Einstellungen',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Minecraft-Einstellungen',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Minecraft-Einstellungen',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Gelten nach einem Neustart.',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final raw in _fields)
                    Builder(builder: (context) {
                      final f = raw as Map;
                      final key = (f['key'] ?? '').toString();
                      final type = (f['type'] ?? '').toString();
                      final label = (f['label'] ?? '').toString();
                      final help = (f['help'] ?? '').toString();
                      if (type == 'bool') {
                        return SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(label),
                          subtitle: help.isEmpty
                              ? null
                              : Text(help,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: BrandColors.muted)),
                          value: _values[key] == 'true',
                          onChanged: (v) => setState(
                              () => _values[key] = v ? 'true' : 'false'),
                        );
                      }
                      if (type == 'select') {
                        final opts = Map<String, String>.from(
                            (f['options'] as Map?)
                                    ?.map((k, v) => MapEntry(
                                        '$k', '$v')) ??
                                const {});
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: DropdownButtonFormField<String>(
                            initialValue: '${_values[key] ?? ''}',
                            decoration: InputDecoration(labelText: label),
                            items: [
                              for (final e in opts.entries)
                                DropdownMenuItem(
                                    value: e.key, child: Text(e.value)),
                            ],
                            onChanged: (v) =>
                                setState(() => _values[key] = v),
                          ),
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextField(
                          keyboardType: type == 'number'
                              ? TextInputType.number
                              : null,
                          decoration: InputDecoration(
                            labelText:
                                help.isEmpty ? label : '$label · $help',
                          ),
                          controller: TextEditingController(
                              text: '${_values[key] ?? ''}'),
                          onChanged: (v) => _values[key] = v,
                        ),
                      );
                    }),
                  const SizedBox(height: 6),
                  AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Speichert …' : 'Speichern'),
            ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Version & Spiel – `GET /servers/{id}/versions`, POST `/version`, `/game`
// ---------------------------------------------------------------------------
class VersionScreen extends ServerSubScreen {
  const VersionScreen({super.key, required super.serverId, super.serverName});

  @override
  ConsumerState<VersionScreen> createState() => _VersionScreenState();
}

class _VersionScreenState extends ConsumerState<VersionScreen> {
  Map<String, dynamic> _d = const {};
  bool _loading = true;
  Object? _error;

  String get id => widget.serverId;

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
      final d = await ref.read(apiClientProvider).get('/servers/$id/versions');
      if (!mounted) return;
      setState(() {
        _d = d.data;
        _loading = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _changeVersion() async {
    final variable = _d['variable'] as Map?;
    final versions =
        ((_d['versions'] as List?) ?? const []).map((v) => '$v').toList();
    final current = '${variable?['value'] ?? ''}';
    final opts = <String, String>{
      for (final v in [...(versions.contains(current) ? <String>[] : [if (current.isNotEmpty) current]), ...versions])
        if (v.isNotEmpty) v: v,
    };
    final r = await askDialog(
      context,
      title: 'Version wechseln',
      fields: [
        AskField('version', 'Version',
            type: 'select', value: current, options: opts),
        const AskField('current_password', 'Dein Passwort',
            type: 'password'),
      ],
      button: 'Wechseln',
      submit: (v) => ref
          .read(apiClientProvider)
          .post('/servers/$id/version', body: v),
    );
    if (r != null) _load();
  }

  Future<void> _changeGame() async {
    final games = ((_d['games'] as List?) ?? const []).cast<Map>();
    final currentGame = '${_d['game'] ?? ''}';
    final opts = <String, String>{
      for (final g in games)
        if ('${g['name']}' != currentGame) '${g['id']}': '${g['name']}',
    };
    final r = await askDialog(
      context,
      title: 'Anderes Spiel',
      text: 'Tippe zur Bestätigung „${widget.serverName ?? ''}“.',
      danger: true,
      fields: [
        AskField('egg_id', 'Neues Spiel',
            type: 'select', options: opts),
        AskField('confirm', 'Servername'),
        const AskField('current_password', 'Dein Passwort',
            type: 'password'),
      ],
      button: 'Spiel wechseln',
      submit: (v) => ref.read(apiClientProvider).post(
            '/servers/$id/game',
            body: {
              'egg_id': int.tryParse('${v['egg_id']}'),
              'confirm': v['confirm'],
              'current_password': v['current_password'],
            },
          ),
    );
    if (r != null && mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Version & Spiel',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Version & Spiel',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final variable = _d['variable'] as Map?;
    final games = ((_d['games'] as List?) ?? const []);
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Version & Spiel',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            if (widget.serverName != null)
              Text(widget.serverName!,
                  style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            if (variable != null) ...[
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${variable['name']}',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    const SizedBox(height: 4),
                    Text(
                      '${variable['value'] ?? '–'}',
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _changeVersion,
              label: 'Version wechseln',
            ),
                    const SizedBox(height: 8),
                    Text(
                      'Der Server installiert die Version und startet '
                      'neu, Welten bleiben. Sicherheitshalber vorher ein '
                      'Backup machen.',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (games.length > 1)
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Spiel',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    const SizedBox(height: 4),
                    Text(
                      '${_d['game'] ?? '–'}',
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    AdaptiveButton(
              onPressed: _changeGame,
              label: 'Anderes Spiel',
              style: AdaptiveButtonStyle.glass,
            ),
                    const SizedBox(height: 8),
                    Text(
                      'Das neue Spiel wird frisch installiert. Dateien '
                      'vom alten Spiel bleiben, also vorher Backup machen '
                      'und aufräumen.',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted),
                    ),
                  ],
                ),
              )
            else if (variable == null)
              const EmptyBox(
                  icon: Icons.layers_outlined,
                  text: 'Für dieses Spiel gibt es nichts umzustellen.'),
          ],
        ),
      ),
    );
  }
}
