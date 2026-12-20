import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/providers.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';

/// Team-Modus (nur Admin/Support) – `GET /team`.
class TeamScreen extends ConsumerStatefulWidget {
  const TeamScreen({super.key});

  @override
  ConsumerState<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends ConsumerState<TeamScreen> {
  Map<String, dynamic> _d = const {};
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
      final d = await ref.read(apiClientProvider).get('/team');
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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Team',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Team',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final nodes = ((_d['nodes'] as List?) ?? const []).cast<Map>();
    final onDuty =
        ((_d['on_duty'] as List?) ?? const []).map((x) => '$x').toList();
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Team',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24),
          children: [
            Text('Tickets, Nodes und Server auf einen Blick.',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _meter(
                      'Offene Tickets',
                      '${_d['tickets_open'] ?? 0}',
                      '${_d['tickets_mine'] ?? 0} für dich'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _meter(
                      'Neue Abos heute',
                      '${_d['new_subs_today'] ?? 0}',
                      _d['today'] != null
                          ? 'Einnahmen ${_d['today']}'
                          : ''),
                ),
              ],
            ),
            if ((_d['mrr'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 12),
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Monatlich wiederkehrend',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    const SizedBox(height: 4),
                    Text('${_d['mrr']}',
                        style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            CardBox(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading:
                        const Icon(Icons.mail_outline, size: 20),
                    title: const Text('Tickets',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      onDuty.isNotEmpty
                          ? 'Im Dienst: ${onDuty.join(', ')}'
                          : 'Gerade niemand im Dienst',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/soon/team/tickets'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.dns_outlined, size: 20),
                    title: const Text('Server suchen',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                        'Name, Kunde oder E-Mail · Start/Stopp',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/soon/team/servers'),
                  ),
                ],
              ),
            ),
            if (nodes.isNotEmpty) ...[
              const SectionTitle('Nodes'),
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final n in nodes)
                      ListTile(
                        leading: Icon(
                          n['up'] == true
                              ? Icons.check_circle_outline
                              : Icons.cancel_outlined,
                          size: 20,
                          color: n['up'] == true
                              ? BrandColors.success
                              : BrandColors.error,
                        ),
                        title: Text('${n['name']}'),
                        subtitle: Text(
                          n['up'] == true
                              ? 'RAM ${n['memory'] ?? '–'} % · Speicher '
                                  '${n['disk'] ?? '–'} %'
                              : 'nicht erreichbar',
                          style: TextStyle(
                              fontSize: 12, color: BrandColors.muted),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _meter(String label, String value, String sub) {
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style:
                  TextStyle(fontSize: 12, color: BrandColors.muted)),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(
                  fontSize: 26, fontWeight: FontWeight.w800)),
          if (sub.isNotEmpty)
            Text(sub,
                style:
                    TextStyle(fontSize: 12, color: BrandColors.muted)),
        ],
      ),
    );
  }
}

/// Team-Ticketliste – `GET /team/tickets?status=`.
class TeamTicketsScreen extends ConsumerStatefulWidget {
  const TeamTicketsScreen({super.key, this.initialStatus = 'open'});

  final String initialStatus;

  @override
  ConsumerState<TeamTicketsScreen> createState() =>
      _TeamTicketsScreenState();
}

class _TeamTicketsScreenState extends ConsumerState<TeamTicketsScreen> {
  late String _status;
  List<dynamic> _items = const [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref
          .read(apiClientProvider)
          .get('/team/tickets?status=$_status');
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

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Tickets',
          ),
      body: Column(
        children: [
          Padding(
            padding: glassListPadding(context, top: 8, bottom: 8, hasTabBar: true),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'open', label: Text('Offen')),
                ButtonSegment(
                    value: 'answered', label: Text('Beantwortet')),
                ButtonSegment(value: 'closed', label: Text('Zu')),
              ],
              selected: {_status},
              onSelectionChanged: (s) {
                setState(() => _status = s.first);
                _load();
              },
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? FailureView(error: _error, retry: _load)
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: _items.isEmpty
                            ? ListView(
                                children: const [
                                  EmptyBox(
                                      icon: Icons.check,
                                      text: 'Nichts offen.'),
                                ],
                              )
                            : ListView(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                                children: [
                                  CardBox(
                                    padding: EdgeInsets.zero,
                                    child: Column(
                                      children: [
                                        for (final raw in _items)
                                          Builder(
                                              builder: (context) {
                                            final t = raw as Map;
                                            return ListTile(
                                              leading: Icon(
                                                Icons
                                                    .mail_outline,
                                                size: 20,
                                                color: t['priority'] ==
                                                        'high'
                                                    ? BrandColors
                                                        .error
                                                    : null,
                                              ),
                                              title: Text(
                                                  '${t['subject']}'),
                                              subtitle: Text(
                                                [
                                                  '#${t['id']}',
                                                  '${t['user'] ?? ''}',
                                                  '${t['last'] ?? ''}',
                                                  if (t['mine'] ==
                                                      true)
                                                    'dir zugewiesen',
                                                ].join(' · '),
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    color: BrandColors
                                                        .muted),
                                              ),
                                              trailing: const Icon(
                                                  Icons
                                                      .chevron_right),
                                              onTap: () => context
                                                  .push(
                                                      '/team/tickets/${t['id']}'),
                                            );
                                          }),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                      ),
          ),
        ],
      ),
    );
  }
}

/// Team-Ticketdetail – `GET/POST /team/tickets/{id}` (+ draft, reply).
class TeamTicketScreen extends ConsumerStatefulWidget {
  const TeamTicketScreen({super.key, required this.ticketId});

  final String ticketId;

  @override
  ConsumerState<TeamTicketScreen> createState() =>
      _TeamTicketScreenState();
}

class _TeamTicketScreenState extends ConsumerState<TeamTicketScreen> {
  Map<String, dynamic> _d = const {};
  bool _loading = true;
  bool _sending = false;
  bool _internal = false;
  bool _close = false;
  Object? _error;
  final _body = TextEditingController();

  String get id => widget.ticketId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref
          .read(apiClientProvider)
          .get('/team/tickets/$id');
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

  Future<void> _aiDraft() async {
    try {
      final r = await ref.read(apiClientProvider)
          .post('/team/tickets/$id/draft', body: <String, dynamic>{});
      _body.text = '${r.data['draft'] ?? ''}';
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  Future<void> _send() async {
    final v = _body.text.trim();
    if (v.length < 2) return;
    setState(() => _sending = true);
    try {
      final r = await ref.read(apiClientProvider).post(
            '/team/tickets/$id/reply',
            body: {
              'body': v,
              'internal': _internal,
              'close': _close,
            },
          );
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'OK').toString());
      _body.clear();
      _load();
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _d.isEmpty) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Ticket',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null && _d.isEmpty) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Ticket',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final user = (_d['user'] as Map?) ?? const {};
    final notes = '${user['notes'] ?? ''}';
    final tags = ((user['tags'] as List?) ?? const []).map((x) => '$x').toList();
    final messages = ((_d['messages'] as List?) ?? const []).cast<Map>();
    final templates =
        ((_d['templates'] as List?) ?? const []).cast<Map>();
    final hasAi = _d['ai'] == true;
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            titleWidget: Text('#${_d['id'] ?? id}'),
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 8, bottom: 24),
          children: [
            Text('${_d['subject'] ?? ''}',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              [
                '#${_d['id'] ?? id}',
                '${user['name'] ?? ''}',
                if ((_d['server'] ?? '').toString().isNotEmpty)
                  '${_d['server']}',
              ].join(' · '),
              style: TextStyle(fontSize: 12, color: BrandColors.muted),
            ),
            if (notes.isNotEmpty || tags.isNotEmpty) ...[
              const SizedBox(height: 12),
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Notizen',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    if (tags.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(tags.join(', '),
                            style: TextStyle(
                                fontSize: 12,
                                color: BrandColors.muted)),
                      ),
                    if (notes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(notes),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            for (final m in messages)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: m['internal'] == true
                      ? BrandColors.warning.withValues(alpha: .08)
                      : (Theme.of(context).brightness == Brightness.dark
                          ? BrandColors.cardAlt
                          : const Color(0xFFEEF1F7)),
                  borderRadius: BorderRadius.circular(16),
                  border: m['internal'] == true
                      ? Border.all(
                          color: BrandColors.warning, width: 1)
                      : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        '${m['name'] ?? ''}',
                        '${m['at'] ?? ''}',
                        if (m['internal'] == true) 'intern',
                      ].where((s) => s.isNotEmpty).join(' · '),
                      style: TextStyle(
                          fontSize: 11, color: BrandColors.muted),
                    ),
                    const SizedBox(height: 4),
                    Text('${m['body'] ?? ''}'),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            if (hasAi || templates.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (hasAi)
                    ActionChip(
                      label: const Text('KI-Vorschlag'),
                      onPressed: _aiDraft,
                    ),
                  for (final t in templates)
                    ActionChip(
                      label: Text('${t['title']}'),
                      onPressed: () =>
                          _body.text = '${t['body'] ?? ''}',
                    ),
                ],
              ),
            const SizedBox(height: 10),
            TextField(
              controller: _body,
              maxLines: 6,
              decoration:
                  const InputDecoration(labelText: 'Antwort'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Interne Notiz'),
              value: _internal,
              onChanged: (v) => setState(() => _internal = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Danach schließen'),
              value: _close,
              onChanged: (v) => setState(() => _close = v),
            ),
            const SizedBox(height: 8),
            AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _sending ? null : _send,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.send, size: 18), const SizedBox(width: 6), Text(_sending ? 'Sendet …' : 'Senden')]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Team-Server such Power-Signale – `GET /team/servers`,
/// `POST /team/servers/{id}/power`.
class TeamServersScreen extends ConsumerStatefulWidget {
  const TeamServersScreen({super.key});

  @override
  ConsumerState<TeamServersScreen> createState() =>
      _TeamServersScreenState();
}

class _TeamServersScreenState extends ConsumerState<TeamServersScreen> {
  List<dynamic> _items = const [];
  bool _loading = true;
  Object? _error;
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(apiClientProvider).get(
          '/team/servers?q=${Uri.encodeComponent(_q.text.trim())}');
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

  void _powerSheet(Map s) {
    showActionsSheet(
      context,
      title: '${s['name']}',
      subtitle: '${s['user'] ?? ''}',
      actions: [
        for (final (sig, label) in [
          ('start', 'Starten'),
          ('restart', 'Neustarten'),
          ('stop', 'Stoppen'),
          ('kill', 'Hart stoppen'),
        ])
          SheetAction(
            icon: sig == 'kill'
                ? Icons.bolt
                : sig == 'start'
                    ? Icons.play_arrow
                    : Icons.power_settings_new,
            label: label,
            danger: sig == 'stop' || sig == 'kill',
            onTap: () async {
              try {
                final r = await ref.read(apiClientProvider).post(
                    '/team/servers/${s['id']}/power',
                    body: {'signal': sig});
                final msg = r.data['message'];
                if (mounted) {
                  await showToast(
                      context, (msg ?? 'OK').toString());
                }
              } on ApiError catch (e) {
                if (mounted) {
                  await showToast(context, e.message, error: true);
                }
              }
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Server',
          ),
      body: Column(
        children: [
          Padding(
            padding: glassListPadding(context, top: 8, bottom: 8, hasTabBar: true),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _q,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                        hintText: 'Name, Kunde oder E-Mail'),
                    onSubmitted: (_) => _load(),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filled(
                  onPressed: _load,
                  tooltip: 'Suchen',
                  icon: const Icon(Icons.search),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? FailureView(error: _error, retry: _load)
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: _items.isEmpty
                            ? ListView(children: const [
                                EmptyBox(
                                    icon: Icons.search,
                                    text: 'Nichts gefunden.'),
                              ])
                            : ListView(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                                children: [
                                  CardBox(
                                    padding: EdgeInsets.zero,
                                    child: Column(
                                      children: [
                                        for (final raw in _items)
                                          Builder(
                                              builder: (context) {
                                            final s = raw as Map;
                                            final color =
                                                s['paused'] == true
                                                    ? BrandColors.error
                                                    : s['state'] ==
                                                            'running'
                                                        ? BrandColors
                                                            .success
                                                        : BrandColors
                                                            .muted;
                                            return ListTile(
                                              leading: Icon(
                                                  Icons.dns_outlined,
                                                  size: 20,
                                                  color: color),
                                              title: Text(
                                                  '${s['name']}'),
                                              subtitle: Text(
                                                [
                                                  '${s['user'] ?? '?'}',
                                                  '${s['game'] ?? ''}',
                                                  '${s['node'] ?? ''}',
                                                  if (s['paused'] ==
                                                      true)
                                                    'pausiert',
                                                ].where((x) =>
                                                        x
                                                            .isNotEmpty)
                                                    .join(' · '),
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    color: BrandColors
                                                        .muted),
                                              ),
                                              trailing: const Icon(
                                                  Icons
                                                      .chevron_right),
                                              onTap: () =>
                                                  _powerSheet(s),
                                            );
                                          }),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                      ),
          ),
        ],
      ),
    );
  }
}
