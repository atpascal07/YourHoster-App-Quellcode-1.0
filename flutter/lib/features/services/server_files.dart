import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/providers.dart';
import '../../core/utils/external.dart';
import '../../core/utils/formatters.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';

/// Gemeinsamer Gerüst-Baustein für die Server-Subscreens.
abstract class ServerSubScreen extends ConsumerStatefulWidget {
  const ServerSubScreen({super.key, required this.serverId, this.serverName});

  final String serverId;
  final String? serverName;
}

// ---------------------------------------------------------------------------
// Backups – `GET/POST /servers/{id}/backups`, Download/Lock/Restore/Delete
// ---------------------------------------------------------------------------
class BackupsScreen extends ServerSubScreen {
  const BackupsScreen({super.key, required super.serverId, super.serverName});

  @override
  ConsumerState<BackupsScreen> createState() => _BackupsScreenState();
}

class _BackupsScreenState extends ConsumerState<BackupsScreen> {
  List<dynamic> _items = const [];
  int _limit = 0;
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
      final d = await ref.read(apiClientProvider).get('/servers/$id/backups');
      if (!mounted) return;
      setState(() {
        _items = (d.data['items'] as List?) ?? const [];
        _limit = (d.data['limit'] as num?)?.toInt() ?? 0;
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
      title: 'Backup erstellen',
      fields: const [AskField('name', 'Name (optional)')],
      button: 'Erstellen',
      submit: (v) => ref.read(apiClientProvider).post(
            '/servers/$id/backups',
            body: {'name': ((v['name'] ?? '') as String).isEmpty ? null : v['name']},
          ),
    );
    if (r != null) Future.delayed(const Duration(milliseconds: 1200), _load);
  }

  void _openItem(Map b) {
    final uuid = (b['uuid'] ?? '').toString();
    final done = b['done'] == true;
    final ok = b['ok'] == true;
    final locked = b['locked'] == true;
    final sub = [
      done ? (ok ? formatBytes((b['size'] as num?) ?? 0) : 'Fehlgeschlagen') : 'Läuft …',
      fmtDate((b['created'] ?? '').toString()),
      if (locked) 'gesperrt',
    ].join(' · ');
    final actions = <SheetAction>[
      if (done && ok) ...[
        SheetAction(
          icon: Icons.download_outlined,
          label: 'Herunterladen',
          onTap: () async {
            try {
              final r = await ref
                  .read(apiClientProvider)
                  .get('/servers/$id/backups/$uuid/download');
              final url = r.data['url'];
              if (url != null) openExternal(url.toString());
            } on ApiError catch (e) {
              if (mounted) await showToast(context, e.message, error: true);
            }
          },
        ),
        SheetAction(
          icon: Icons.settings_backup_restore,
          label: 'Wiederherstellen',
          subtitle: 'Der Server wird dafür gestoppt',
          onTap: () async {
            final r = await askDialog(
              context,
              title: 'Backup wiederherstellen?',
              text: 'Der Server wird gestoppt und auf den Stand des '
                  'Backups zurückgesetzt.',
              danger: true,
              fields: const [
                AskField('truncate', 'Vorher alle Dateien löschen?',
                    type: 'select',
                    value: '0',
                    options: {
                      '0': 'Nein, nur überschreiben',
                      '1': 'Ja, Server vorher leeren',
                    }),
              ],
              button: 'Wiederherstellen',
              submit: (v) => ref.read(apiClientProvider).post(
                    '/servers/$id/backups/$uuid/restore',
                    body: {'truncate': v['truncate'] == '1'},
                  ),
            );
            if (r != null) _load();
          },
        ),
      ],
      SheetAction(
        icon: locked ? Icons.lock_open_outlined : Icons.lock_outline,
        label: locked ? 'Entsperren' : 'Sperren',
        subtitle: 'Gesperrte Backups können nicht gelöscht werden',
        onTap: () async {
          try {
            await ref.read(apiClientProvider).post(
                '/servers/$id/backups/$uuid/lock',
                body: <String, dynamic>{});
            _load();
          } on ApiError catch (e) {
            if (mounted) await showToast(context, e.message, error: true);
          }
        },
      ),
      if (!locked)
        SheetAction(
          icon: Icons.delete_outline,
          label: 'Löschen',
          danger: true,
          onTap: () async {
            final r = await askDialog(
              context,
              title: 'Backup löschen?',
              text: '„${b['name']}“ ist danach weg.',
              danger: true,
              fields: const [],
              button: 'Löschen',
              submit: (v) => ref
                  .read(apiClientProvider)
                  .delete('/servers/$id/backups/$uuid'),
            );
            if (r != null) _load();
          },
        ),
    ];
    showActionsSheet(
      context,
      title: (b['name'] ?? '').toString(),
      subtitle: sub,
      actions: actions,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Backups',
          ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? FailureView(error: _error, retry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
                    children: [
                      if (widget.serverName != null)
                        Text(widget.serverName!,
                            style: TextStyle(color: BrandColors.muted)),
                      const SizedBox(height: 12),
                      CardBox(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Belegt',
                                style: TextStyle(
                                    fontSize: 12, color: BrandColors.muted)),
                            const SizedBox(height: 4),
                            Text(
                              '${_items.length} von $_limit',
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 12),
                            AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _items.length >= _limit ? null : _create,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.add, size: 18), const SizedBox(width: 6), const Text('Backup erstellen')]),
            ),
                            if (_items.length >= _limit)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Text(
                                  'Alle Plätze belegt. Lösch ein altes '
                                  'Backup, gesperrte zuerst entsperren.',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: BrandColors.muted),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_items.isEmpty)
                        const EmptyBox(
                            icon: Icons.archive_outlined,
                            text: 'Noch keine Backups.')
                      else
                        CardBox(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (final b in _items)
                                ListTile(
                                  leading: Icon(
                                      b['locked'] == true
                                          ? Icons.lock_outline
                                          : Icons.archive_outlined,
                                      size: 20),
                                  title: Text((b['name'] ?? '').toString()),
                                  subtitle: Text(
                                    [
                                      b['done'] != true
                                          ? 'Läuft …'
                                          : b['ok'] == true
                                              ? formatBytes(
                                                  (b['size'] as num?) ?? 0)
                                              : 'Fehlgeschlagen',
                                      fmtDate((b['created'] ?? '')
                                          .toString()),
                                    ].join(' · '),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: BrandColors.muted),
                                  ),
                                  trailing:
                                      const Icon(Icons.chevron_right),
                                  onTap: () => _openItem(b as Map),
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
// Datenbanken – `GET/POST/DELETE /servers/{id}/databases`, rotate
// ---------------------------------------------------------------------------
class DatabasesScreen extends ServerSubScreen {
  const DatabasesScreen({super.key, required super.serverId, super.serverName});

  @override
  ConsumerState<DatabasesScreen> createState() => _DatabasesScreenState();
}

class _DatabasesScreenState extends ConsumerState<DatabasesScreen> {
  List<dynamic> _items = const [];
  int _limit = 0;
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
          await ref.read(apiClientProvider).get('/servers/$id/databases');
      if (!mounted) return;
      setState(() {
        _items = (d.data['items'] as List?) ?? const [];
        _limit = (d.data['limit'] as num?)?.toInt() ?? 0;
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
      title: 'Datenbank anlegen',
      fields: const [
        AskField('name', 'Name (Buchstaben, Zahlen, _)'),
        AskField('remote', 'Zugriff erlauben von', value: '%'),
      ],
      button: 'Anlegen',
      submit: (v) => ref
          .read(apiClientProvider)
          .post('/servers/$id/databases', body: v),
    );
    if (r != null) _load();
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) await showToast(context, 'Kopiert');
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Datenbanken',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Datenbanken',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Datenbanken',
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
            CardBox(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Belegt',
                            style: TextStyle(
                                fontSize: 12, color: BrandColors.muted)),
                        Text(
                          '${_items.length} von $_limit',
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _items.length >= _limit ? null : _create,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.add, size: 18), const SizedBox(width: 6), const Text('Anlegen')]),
            ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_items.isEmpty)
              const EmptyBox(
                  icon: Icons.storage_outlined,
                  text: 'Noch keine Datenbanken.')
            else ...[
              for (final raw in _items) _dbCard(raw as Map),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Center(
                  child: Text('Antippen zum Kopieren.',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dbCard(Map db) {
    final rows = [
      (Icons.language, 'Host', '${db['host']}'),
      (Icons.storage_outlined, 'Datenbank', '${db['name']}'),
      (Icons.person_outline, 'Benutzer', '${db['user']}'),
      (Icons.key_outlined, 'Passwort', '••••••••••'),
    ];
    final dbId = (db['id'] as num?)?.toInt();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: CardBox(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.storage_outlined),
              title: Text('${db['name']}'),
              subtitle: Text(
                'Zugriff von ${db['remote'] == '%' ? 'überall' : db['remote']}',
                style:
                    TextStyle(fontSize: 12, color: BrandColors.muted),
              ),
            ),
            for (final (icon, label, value) in rows)
              ListTile(
                dense: true,
                leading: Icon(icon, size: 20, color: BrandColors.muted),
                title: Text(label,
                    style: TextStyle(
                        fontSize: 12, color: BrandColors.muted)),
                subtitle: Text(
                  value,
                  style: const TextStyle(
                      fontFamily: 'monospace', fontSize: 15),
                ),
                trailing:
                    const Icon(Icons.copy, size: 18),
                onTap: () => _copy(value),
              ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.refresh, size: 20),
              title: const Text('Neues Passwort'),
              onTap: () async {
                final r = await askDialog(
                  context,
                  title: 'Neues Passwort setzen?',
                  text: 'Das alte Passwort funktioniert danach nicht '
                      'mehr. Trag das neue in deiner Server-Konfiguration '
                      'ein.',
                  fields: const [],
                  button: 'Neues Passwort',
                  submit: (v) => ref.read(apiClientProvider).post(
                      '/servers/$id/databases/$dbId/rotate',
                      body: <String, dynamic>{}),
                );
                if (r != null) _load();
              },
            ),
            ListTile(
              dense: true,
              leading: Icon(Icons.delete_outline,
                  size: 20, color: BrandColors.error),
              title: Text('Löschen',
                  style: TextStyle(color: BrandColors.error)),
              onTap: () async {
                final r = await askDialog(
                  context,
                  title: '„${db['name']}“ löschen?',
                  text: 'Alle Daten in dieser Datenbank sind danach weg.',
                  danger: true,
                  fields: const [],
                  button: 'Löschen',
                  submit: (v) => ref
                      .read(apiClientProvider)
                      .delete('/servers/$id/databases/$dbId'),
                );
                if (r != null) _load();
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Startparameter – `GET/PUT /servers/{id}/startup`
// ---------------------------------------------------------------------------
class StartupScreen extends ServerSubScreen {
  const StartupScreen({super.key, required super.serverId, super.serverName});

  @override
  ConsumerState<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends ConsumerState<StartupScreen> {
  String _command = '';
  List<dynamic> _variables = const [];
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
      final d = await ref.read(apiClientProvider).get('/servers/$id/startup');
      if (!mounted) return;
      setState(() {
        _command = (d.data['command'] ?? '') as String;
        _variables = (d.data['variables'] as List?) ?? const [];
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

  Future<void> _edit(Map v) async {
    final rules = (v['rules'] ?? '').toString();
    final yesNo = RegExp(r'boolean|in:0,1|in:true,false').hasMatch(rules);
    final opts = yesNo
        ? (rules.contains('true')
            ? const {'true': 'Ja (true)', 'false': 'Nein (false)'}
            : const {'1': 'Ja (1)', '0': 'Nein (0)'})
        : null;
    final r = await askDialog(
      context,
      title: (v['name'] ?? '').toString(),
      text: (v['description'] ?? '').toString(),
      fields: [
        AskField(
          'value',
          'Wert',
          type: yesNo ? 'select' : 'text',
          value: (v['value'] ?? '').toString(),
          options: opts,
        ),
      ],
      button: 'Speichern',
      submit: (vals) => ref.read(apiClientProvider).put(
            '/servers/$id/startup',
            body: {'key': v['env'], 'value': vals['value']},
          ),
    );
    if (r != null) _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Startparameter',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Startparameter',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Startparameter',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Änderungen gelten nach einem Neustart.',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Startbefehl',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted)),
                  const SizedBox(height: 4),
                  Text(
                    _command,
                    style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        color: BrandColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            CardBox(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final raw in _variables)
                    Builder(builder: (context) {
                      final v = raw as Map;
                      final editable = v['editable'] == true;
                      return ListTile(
                        title: Text((v['name'] ?? '').toString()),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (v['value'] ?? '').toString().isEmpty
                                  ? '–'
                                  : (v['value'] ?? '').toString(),
                              style: const TextStyle(
                                  fontFamily: 'monospace', fontSize: 13),
                            ),
                            if ((v['description'] ?? '')
                                .toString()
                                .isNotEmpty)
                              Text(
                                (v['description'] ?? '').toString(),
                                style: TextStyle(
                                    fontSize: 12,
                                    color: BrandColors.muted),
                              ),
                          ],
                        ),
                        trailing: Icon(
                          editable
                              ? Icons.chevron_right
                              : Icons.lock_outline,
                          size: 20,
                          color: editable ? null : BrandColors.muted,
                        ),
                        enabled: editable,
                        onTap: editable ? () => _edit(v) : null,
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
// Mitglieder – `GET/POST/PUT/DELETE /servers/{id}/members`
// ---------------------------------------------------------------------------
const kPerms = {
  'power': 'Starten und stoppen',
  'backups': 'Backups',
  'databases': 'Datenbanken',
  'settings': 'Einstellungen',
  'panel': 'Zugang zum Game-Panel (Dateien, Konsole)',
};

class MembersScreen extends ServerSubScreen {
  const MembersScreen({super.key, required super.serverId, super.serverName});

  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends ConsumerState<MembersScreen> {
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
      final d = await ref.read(apiClientProvider).get('/servers/$id/members');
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

  Future<void> _invite() async {
    final r = await askDialog(
      context,
      title: 'Einladen',
      text: 'Die Person bekommt eine E-Mail und braucht ein '
          'Your-Hoster-Konto mit dieser Adresse.',
      fields: [
        const AskField('email', 'E-Mail-Adresse', type: 'email'),
        const AskField('permissions', 'Darf',
            type: 'checks',
            checked: ['power'],
            options: kPerms),
      ],
      button: 'Einladung senden',
      submit: (v) => ref
          .read(apiClientProvider)
          .post('/servers/$id/members', body: v),
    );
    if (r != null) _load();
  }

  void _openMember(Map m) {
    final mid = (m['id'] as num?)?.toInt();
    showActionsSheet(
      context,
      title: (m['name'] ?? m['email'] ?? '').toString(),
      subtitle: (m['email'] ?? '').toString(),
      actions: [
        SheetAction(
          icon: Icons.security_outlined,
          label: 'Rechte ändern',
          onTap: () async {
            final r = await askDialog(
              context,
              title: 'Rechte',
              fields: [
                AskField('permissions', 'Darf',
                    type: 'checks',
                    checked:
                        ((m['permissions'] as List?) ?? const []).cast<String>(),
                    options: kPerms),
              ],
              button: 'Speichern',
              submit: (v) => ref.read(apiClientProvider).put(
                    '/servers/$id/members/$mid',
                    body: v,
                  ),
            );
            if (r != null) _load();
          },
        ),
        SheetAction(
          icon: Icons.person_remove_outlined,
          label: 'Zugriff entfernen',
          danger: true,
          onTap: () async {
            try {
              final r = await ref
                  .read(apiClientProvider)
                  .delete('/servers/$id/members/$mid');
              final msg = r.data['message'];
              if (mounted) {
                await showToast(
                    context, (msg ?? 'Entfernt').toString());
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
            title: 'Mitglieder',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Mitglieder',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Mitglieder',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Bis zu 10 Personen können mitverwalten.',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 14),
            AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _invite,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.person_add_alt, size: 18), const SizedBox(width: 6), const Text('Jemanden einladen')]),
            ),
            const SizedBox(height: 14),
            if (_items.isEmpty)
              const EmptyBox(
                  icon: Icons.people_outline,
                  text: 'Noch niemand eingeladen.')
            else
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final raw in _items)
                      Builder(builder: (context) {
                        final m = raw as Map;
                        final perms =
                            ((m['permissions'] as List?) ?? const [])
                                .map((p) =>
                                    (kPerms[p] ?? '$p').split(' (').first)
                                .join(', ');
                        return ListTile(
                          leading: const Icon(Icons.person_outline),
                          title: Text(
                              (m['name'] ?? m['email'] ?? '').toString()),
                          subtitle: Text(
                            [
                              m['accepted'] == true
                                  ? (m['email'] ?? '').toString()
                                  : 'Einladung offen · ${m['email']}',
                              perms.isEmpty ? 'Nur ansehen' : perms,
                            ].join('\n'),
                            style: TextStyle(
                                fontSize: 12, color: BrandColors.muted),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _openMember(m),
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
