import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/providers.dart';
import '../../core/utils/external.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';
import 'server_files.dart' show ServerSubScreen;

// ---------------------------------------------------------------------------
// Mods & Modpacks – `GET/POST/DELETE /servers/{id}/mods`, `GET .../mods/search`
// ---------------------------------------------------------------------------
class ModsScreen extends ServerSubScreen {
  const ModsScreen({super.key, required super.serverId, super.serverName});

  @override
  ConsumerState<ModsScreen> createState() => _ModsScreenState();
}

class _ModsScreenState extends ConsumerState<ModsScreen> {
  bool _modpacks = false;
  String _source = 'modrinth';
  List<dynamic> _installed = const [];
  List<dynamic> _results = const [];
  bool _searching = false;
  String? _searchError;
  bool _loading = true;
  Object? _error;
  final _query = TextEditingController();

  String get id => widget.serverId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(apiClientProvider).get('/servers/$id/mods');
      if (!mounted) return;
      setState(() {
        _modpacks = d.data['modpacks'] == true;
        _installed = (d.data['installed'] as List?) ?? const [];
        _loading = false;
      });
      _search();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _search() async {
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final q = Uri.encodeComponent(_query.text.trim());
      final r = await ref
          .read(apiClientProvider)
          .get('/servers/$id/mods/search?source=$_source&q=$q');
      if (!mounted) return;
      setState(() {
        _results = (r.data['items'] as List?) ?? const [];
        _searching = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _searchError = e.message;
        _results = const [];
        _searching = false;
      });
    }
  }

  Future<void> _install(String modId) async {
    if (_source == 'curseforge') {
      final ok = await confirmDlg(
        context,
        'Das Pack wird in den Serverordner entpackt und kann Dateien '
        'überschreiben. Mach vorher ein Backup und stopp den Server.',
        okLabel: 'Installieren',
      );
      if (!ok) return;
    }
    try {
      final r = await ref.read(apiClientProvider).post(
            '/servers/$id/mods',
            body: {'source': _source, 'id': modId},
          );
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'OK').toString());
      _load();
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  Future<void> _remove(dynamic modId) async {
    try {
      final r = await ref
          .read(apiClientProvider)
          .delete('/servers/$id/mods/$modId');
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'OK').toString());
      _load();
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Plugins & Mods',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Plugins & Mods',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Plugins & Mods',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Danach den Server neu starten.',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            if (_modpacks)
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'modrinth', label: Text('Mods')),
                  ButtonSegment(
                      value: 'curseforge', label: Text('Modpacks')),
                ],
                selected: {_source},
                onSelectionChanged: (s) {
                  setState(() => _source = s.first);
                  _search();
                },
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _query,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                        hintText: 'z. B. LuckPerms, WorldEdit'),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filled(
                  onPressed: _search,
                  tooltip: 'Suchen',
                  icon: const Icon(Icons.search),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_searching)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_searchError != null)
              EmptyBox(icon: Icons.search, text: _searchError!)
            else if (_results.isNotEmpty)
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final raw in _results)
                      Builder(builder: (context) {
                        final m = raw as Map;
                        return ListTile(
                          title: Text('${m['title']}'),
                          subtitle: Text(
                            '${m['description'] ?? ''}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12, color: BrandColors.muted),
                          ),
                          trailing: AdaptiveButton(
              onPressed: () => _install('${m['id']}'),
              label: 'Installieren',
              style: AdaptiveButtonStyle.glass,
              minSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(
                                  horizontal: 12),
            ),
                        );
                      }),
                  ],
                ),
              )
            else
              const EmptyBox(
                  icon: Icons.search, text: 'Nichts gefunden.'),
            if (_installed.isNotEmpty) ...[
              const SectionTitle('Hier installiert'),
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final raw in _installed)
                      Builder(builder: (context) {
                        final m = raw as Map;
                        final status = (m['status'] ?? '').toString();
                        return ListTile(
                          title: Text('${m['name']}'),
                          subtitle: Text(
                            [
                              '${m['version'] ?? ''}',
                              if (status == 'pending')
                                'wird installiert …'
                              else if (status == 'failed')
                                'fehlgeschlagen',
                            ].where((s) => s.isNotEmpty).join(' · '),
                            style: TextStyle(
                                fontSize: 12, color: BrandColors.muted),
                          ),
                          trailing: m['removable'] == true
                              ? AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () => _remove(m['id']),
              label: 'Entfernen',
            )
                              : null,
                        );
                      }),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Öffentliche Seite – `GET/PUT /servers/{id}/page`, `PUT .../address`
// ---------------------------------------------------------------------------
class PageScreen extends ServerSubScreen {
  const PageScreen({super.key, required super.serverId, super.serverName});

  @override
  ConsumerState<PageScreen> createState() => _PageScreenState();
}

class _PageScreenState extends ConsumerState<PageScreen> {
  Map<String, dynamic> _d = const {};
  bool _loading = true;
  bool _saving = false;
  Object? _error;

  late final TextEditingController _subdomain;
  late final TextEditingController _slug;
  late final TextEditingController _tagline;
  late final TextEditingController _description;
  late final TextEditingController _discord;
  late final TextEditingController _website;
  late final TextEditingController _color;
  bool _enabled = false;
  bool _listed = false;
  final Set<String> _tags = {};

  String get id => widget.serverId;

  @override
  void initState() {
    super.initState();
    _subdomain = TextEditingController();
    _slug = TextEditingController();
    _tagline = TextEditingController();
    _description = TextEditingController();
    _discord = TextEditingController();
    _website = TextEditingController();
    _color = TextEditingController();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _subdomain, _slug, _tagline, _description, _discord, _website, _color,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(apiClientProvider).get('/servers/$id/page');
      if (!mounted) return;
      final p = (d.data['page'] as Map?) ?? const {};
      final sub = d.data['subdomain'] as Map?;
      setState(() {
        _d = d.data;
        _subdomain.text = '${sub?['value'] ?? ''}';
        _slug.text = '${p['slug'] ?? ''}';
        _tagline.text = '${p['tagline'] ?? ''}';
        _description.text = '${p['description'] ?? ''}';
        _discord.text = '${p['discord_url'] ?? ''}';
        _website.text = '${p['website_url'] ?? ''}';
        _color.text = '${p['color'] ?? '#3d6bff'}';
        _enabled = p['enabled'] == true;
        _listed = p['listed'] == true;
        _tags
          ..clear()
          ..addAll(((p['tags'] as List?) ?? const []).map((t) => '$t'));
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

  Future<void> _saveAddress() async {
    try {
      final r = await ref.read(apiClientProvider).put(
            '/servers/$id/address',
            body: {
              'subdomain': _subdomain.text.trim().toLowerCase().isEmpty
                  ? null
                  : _subdomain.text.trim().toLowerCase(),
            },
          );
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'OK').toString());
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final r = await ref.read(apiClientProvider).put(
            '/servers/$id/page',
            body: {
              'enabled': _enabled,
              'listed': _listed,
              'slug': _slug.text.trim().toLowerCase(),
              'tagline': _tagline.text.isEmpty ? null : _tagline.text,
              'description':
                  _description.text.isEmpty ? null : _description.text,
              'tags': _tags.toList(),
              'discord_url': _discord.text.isEmpty ? null : _discord.text,
              'website_url': _website.text.isEmpty ? null : _website.text,
              'color': _color.text,
            },
          );
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'Gespeichert').toString());
      _load();
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) await showToast(context, 'Kopiert');
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Öffentliche Seite',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Öffentliche Seite',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final sub = _d['subdomain'] as Map?;
    final isPublic = _d['public'] == true;
    final base = '${_d['base'] ?? ''}'.replaceFirst(RegExp(r'^https?://'), '');
    final url = '${_d['url'] ?? ''}';
    final allTags =
        ((_d['all_tags'] as List?) ?? const []).map((t) => '$t').toList();
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Öffentliche Seite',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Live-Status, Adresse und Vote-Button für deine Spieler.',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            if (sub != null) ...[
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Einfache Adresse',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _subdomain,
                            maxLength: 30,
                            autocorrect: false,
                            decoration: const InputDecoration(
                                counterText: '',
                                hintText: 'meinserver'),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(left: 6, bottom: 16),
                          child: Text('.${sub['domain']}',
                              style:
                                  TextStyle(color: BrandColors.muted)),
                        ),
                        IconButton(
                          onPressed: _saveAddress,
                          tooltip: 'Speichern',
                          icon: const Icon(Icons.check),
                        ),
                      ],
                    ),
                    Text(
                      sub['minecraft'] == true
                          ? 'Spieler joinen ohne Port. Leer = Adresse entfernen.'
                          : 'Bei diesem Spiel hängen Spieler noch den Port an.',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (isPublic) ...[
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Deine Seite',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    const SizedBox(height: 4),
                    Text(
                      url.replaceFirst(RegExp(r'^https?://'), ''),
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _stat('${_d['views'] ?? 0}', 'Besuche'),
                        const SizedBox(width: 24),
                        _stat('${_d['votes'] ?? 0}', 'Stimmen (30 Tage)'),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () => openExternal(url),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.open_in_new, size: 18), const SizedBox(width: 6), const Text('Seite öffnen')]),
            ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () => _copy(url),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.copy, size: 18), const SizedBox(width: 6), const Text('Link kopieren')]),
            ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () =>
                                _copy('${_d['widget'] ?? ''}'),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.copy, size: 18), const SizedBox(width: 6), const Text('Widget-Link')]),
            ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Seite ist online'),
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                  ),
                  if (_d['list_enabled'] == true)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('In der Serverliste zeigen'),
                      subtitle: Text('Spieler finden dich dort und können voten',
                          style: TextStyle(
                              fontSize: 12, color: BrandColors.muted)),
                      value: _listed,
                      onChanged: (v) => setState(() => _listed = v),
                    ),
                  TextField(
                    controller: _slug,
                    maxLength: 40,
                    autocorrect: false,
                    decoration: InputDecoration(
                        counterText: '',
                        labelText: 'Adresse · $base…'),
                  ),
                  TextField(
                    controller: _tagline,
                    maxLength: 120,
                    decoration: const InputDecoration(
                        counterText: '', labelText: 'Kurzbeschreibung'),
                  ),
                  TextField(
                    controller: _description,
                    maxLines: 5,
                    maxLength: 3000,
                    decoration: const InputDecoration(
                        counterText: '', labelText: 'Über den Server'),
                  ),
                  const SizedBox(height: 6),
                  Text('Tags (bis zu 6)',
                      style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final t in allTags)
                        FilterChip(
                          label: Text(t),
                          selected: _tags.contains(t),
                          onSelected: (v) => setState(() {
                            if (v && _tags.length < 6) {
                              _tags.add(t);
                            } else {
                              _tags.remove(t);
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _discord,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                        labelText: 'Discord-Einladung',
                        hintText: 'https://discord.gg/…'),
                  ),
                  TextField(
                    controller: _website,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                        labelText: 'Website', hintText: 'https://'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _color,
                    decoration: const InputDecoration(
                        labelText: 'Farbe (RRGGBB, z. B. #3d6bff)'),
                  ),
                  const SizedBox(height: 14),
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

  Widget _stat(String value, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value,
            style:
                const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        Text(label,
            style: TextStyle(fontSize: 12, color: BrandColors.muted)),
      ],
    );
  }
}
