import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/providers.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';

/// Tab „Support“ – Ticketliste, Verfügbarkeit, Hilfe-Center-Einstieg
/// (`GET /tickets`) wie `supportScreen()` der Alt-App.
class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen> {
  List<dynamic> _tickets = const [];
  Map<String, dynamic>? _availability;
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
      final d = await ref.read(apiClientProvider).get('/tickets');
      if (!mounted) return;
      setState(() {
        _tickets = (d.data['tickets'] as List?) ?? const [];
        _availability = d.data['availability'] as Map<String, dynamic>?;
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

  void _newTicket() => context.push('/support/ticket-new');

  @override
  Widget build(BuildContext context) {
    if (_loading && _tickets.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _tickets.isEmpty) {
      return FailureView(error: _error, retry: _load);
    }
    final av = _availability;
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: '',
            actions: [
              AdaptiveAppBarAction(
                iosSymbol: 'plus.circle',
                icon: Icons.add_circle_outline,
                onPressed: _newTicket, label: 'Neues Ticket',
              ),
            ],
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text(
              'Support',
              style: Theme.of(context)
                  .textTheme
                  .headlineLarge
                  ?.copyWith(fontWeight: FontWeight.w800, fontSize: 32),
            ),
            Text(
              'Wir antworten meist innerhalb weniger Stunden.',
              style: Theme.of(context)
                  .textTheme
                  .bodyLarge
                  ?.copyWith(color: BrandColors.muted),
            ),
            const SizedBox(height: 14),
            if (av != null)
              CardBox(
                child: Row(
                  children: [
                    Icon(
                      av['online'] == true
                          ? Icons.check_circle_outline
                          : Icons.schedule,
                      color: av['online'] == true
                          ? BrandColors.success
                          : BrandColors.warning,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('${av['text'] ?? ''}'),
                    ),
                  ],
                ),
              ),
            if (av != null) const SizedBox(height: 10),
            if (_tickets.isEmpty)
              CardBox(
                child: Column(
                  children: [
                    const EmptyBox(
                      icon: Icons.support_agent_outlined,
                      text: 'Noch keine Tickets. Wenn etwas nicht klappt, '
                          'schreib uns.',
                    ),
                    AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _newTicket,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.add, size: 18), const SizedBox(width: 6), const Text('Ticket erstellen')]),
            ),
                  ],
                ),
              )
            else
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final raw in _tickets)
                      Builder(builder: (context) {
                        final t = raw as Map;
                        return ListTile(
                          leading:
                              const Icon(Icons.mail_outline, size: 20),
                          title: Text('${t['subject']}'),
                          subtitle: Text(
                            [
                              '#${t['id']}',
                              if ((t['server'] ?? '').toString().isNotEmpty)
                                '${t['server']}',
                              '${t['last_reply'] ?? ''}',
                            ].join(' · '),
                            style: TextStyle(
                                fontSize: 12, color: BrandColors.muted),
                          ),
                          trailing: _ticketPill(
                              '${t['status']}', '${t['status_label']}'),
                          onTap: () =>
                              context.push('/support/ticket/${t['id']}'),
                        );
                      }),
                  ],
                ),
              ),
            const SectionTitle('Selbst nachlesen'),
            CardBox(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.description_outlined, size: 20),
                title: const Text('Hilfe-Center',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('Anleitungen und häufige Fragen',
                    style: TextStyle(
                        fontSize: 12, color: BrandColors.muted)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/support/help'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _ticketPill(String status, String label) {
    final color = status == 'answered'
        ? BrandColors.accent
        : status == 'closed'
            ? BrandColors.muted
            : BrandColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
            fontSize: 11, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

Widget ticketPill(String status, String label) =>
    _SupportScreenState._ticketPill(status, label);

// ---------------------------------------------------------------------------
// Ticket-Detail – `GET /tickets/{id}`, `/reply`, `/rate`, `/close`
// ---------------------------------------------------------------------------
class TicketScreen extends ConsumerStatefulWidget {
  const TicketScreen({super.key, required this.ticketId});

  final String ticketId;

  @override
  ConsumerState<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends ConsumerState<TicketScreen> {
  Map<String, dynamic>? _t;
  bool _loading = true;
  bool _sending = false;
  Object? _error;
  final _reply = TextEditingController();

  String get id => widget.ticketId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(apiClientProvider).get('/tickets/$id');
      if (!mounted) return;
      setState(() {
        _t = d.data['ticket'] as Map<String, dynamic>?;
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

  Future<void> _send() async {
    final v = _reply.text.trim();
    if (v.length < 2) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(apiClientProvider)
          .post('/tickets/$id/reply', body: {'body': v});
      _reply.clear();
      await _load();
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _rate(bool good) async {
    if (good) {
      try {
        final r = await ref
            .read(apiClientProvider)
            .post('/tickets/$id/rate', body: {'rating': 1});
        final msg = r.data['message'];
        if (mounted) await showToast(context, (msg ?? 'Danke!').toString());
        _load();
      } on ApiError catch (e) {
        if (mounted) await showToast(context, e.message, error: true);
      }
      return;
    }
    final r = await askDialog(
      context,
      title: 'Was können wir besser machen?',
      fields: const [AskField('rating_comment', 'Dein Feedback (optional)')],
      button: 'Senden',
      submit: (v) => ref.read(apiClientProvider).post(
            '/tickets/$id/rate',
            body: {
              'rating': -1,
              'rating_comment':
                  ((v['rating_comment'] ?? '') as String).isEmpty
                      ? null
                      : v['rating_comment'],
            },
          ),
    );
    if (r != null) _load();
  }

  Future<void> _close() async {
    try {
      await ref
          .read(apiClientProvider)
          .post('/tickets/$id/close', body: <String, dynamic>{});
      _load();
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _t == null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Ticket',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null && _t == null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Ticket',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final t = _t ?? const <String, dynamic>{};
    final messages = ((t['messages'] as List?) ?? const []).cast<Map>();
    final closed = t['status'] == 'closed';
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            titleWidget: Text('#${t['id']}'),
          ),
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: glassListPadding(context, top: 8, bottom: 16, hasTabBar: true),
                children: [
                  Text(
                    '${t['subject']}',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        [
                          '#${t['id']}',
                          if ((t['server'] ?? '').toString().isNotEmpty)
                            '${t['server']}',
                        ].join(' · '),
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted),
                      ),
                      const SizedBox(width: 8),
                      ticketPill('${t['status']}', '${t['status_label']}'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  for (final m in messages)
                    Align(
                      alignment: m['staff'] == true
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        constraints: BoxConstraints(
                            maxWidth:
                                MediaQuery.of(context).size.width * .82),
                        decoration: BoxDecoration(
                          color: m['staff'] == true
                              ? (Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? BrandColors.cardAlt
                                  : const Color(0xFFEEF1F7))
                              : BrandColors.accent,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${m['author']} · ${m['date']}',
                              style: TextStyle(
                                fontSize: 11,
                                color: m['staff'] == true
                                    ? BrandColors.muted
                                    : Colors.white.withValues(alpha: .8),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${m['body']}',
                              style: TextStyle(
                                color: m['staff'] == true
                                    ? null
                                    : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (t['can_rate'] == true) ...[
                    CardBox(
                      child: Column(
                        children: [
                          const Text('War die Hilfe gut?',
                              style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700)),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () => _rate(true),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.thumb_up, size: 18), const SizedBox(width: 6), const Text('Ja')]),
            ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () => _rate(false),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.thumb_down, size: 18), const SizedBox(width: 6), const Text('Nein')]),
            ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ] else if ((t['rating'] as num?) != null) ...[
                    const SizedBox(height: 12),
                    Center(
                      child: Text(
                        (t['rating'] as num) > 0
                            ? 'Danke für deine Bewertung!'
                            : 'Danke für dein Feedback, wir schauen uns '
                                'das an.',
                        style: TextStyle(
                            fontSize: 13, color: BrandColors.muted),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _close,
              child: Text(closed
                        ? 'Ticket wieder öffnen'
                        : 'Ticket schließen'),
            ),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _reply,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 10000,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: closed
                            ? 'Antworten öffnet das Ticket wieder'
                            : 'Antwort schreiben …',
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    tooltip: 'Senden',
                    icon: const Icon(Icons.send),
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

// ---------------------------------------------------------------------------
// Neues Ticket – `GET /tickets` (Kategorien+Server), `POST /tickets`
// ---------------------------------------------------------------------------
class NewTicketScreen extends ConsumerStatefulWidget {
  const NewTicketScreen({
    super.key,
    this.categories,
    this.servers,
    this.serverId,
  });

  final List<dynamic>? categories;
  final List<dynamic>? servers;
  final String? serverId;

  @override
  ConsumerState<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends ConsumerState<NewTicketScreen> {
  List<dynamic> _categories = const [];
  List<dynamic> _servers = const [];
  bool _loading = true;
  bool _sending = false;
  Object? _error;
  String? _category;
  dynamic _serverId;
  final _subject = TextEditingController();
  final _body = TextEditingController();

  @override
  void initState() {
    super.initState();
    _categories = widget.categories ?? const [];
    _servers = widget.servers ?? const [];
    _serverId = widget.serverId;
    if (widget.categories != null && widget.servers != null) {
      _loading = false;
      _initDefaults();
    } else {
      _load();
    }
  }

  void _initDefaults() {
    _category = widget.serverId != null ? 'technical' : 'general';
    if (_categories.isNotEmpty &&
        !_categories.any((c) => c['key'] == _category)) {
      _category = '${_categories.first['key']}';
    }
  }

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(apiClientProvider).get('/tickets');
      if (!mounted) return;
      setState(() {
        _categories = (d.data['categories'] as List?) ?? const [];
        _servers = (d.data['servers'] as List?) ?? const [];
        _loading = false;
      });
      _initDefaults();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _send() async {
    final subject = _subject.text.trim();
    final body = _body.text.trim();
    if (subject.isEmpty || body.isEmpty) return;
    setState(() => _sending = true);
    try {
      final r = await ref.read(apiClientProvider).post(
            '/tickets',
            body: {
              'subject': subject,
              'category': _category,
              'server_id': _serverId,
              'body': body,
            },
          );
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'OK').toString());
      if (mounted) {
        context.pop();
        context.push('/support/ticket/${r.data['id']}');
      }
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Neues Ticket',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Neues Ticket',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Neues Ticket',
          ),
      body: ListView(
        padding: glassListPadding(context, top: 8, bottom: 24, hasTabBar: true),
        children: [
          Text('Beschreib kurz, was nicht klappt.',
              style: TextStyle(color: BrandColors.muted)),
          const SizedBox(height: 14),
          TextField(
            controller: _subject,
            maxLength: 150,
            decoration: const InputDecoration(
                counterText: '', labelText: 'Betreff'),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Thema'),
            items: [
              for (final c in _categories)
                DropdownMenuItem(
                  value: '${c['key']}',
                  child: Text('${c['label']}'),
                ),
            ],
            onChanged: (v) => setState(() => _category = v),
          ),
          if (_servers.isNotEmpty) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<dynamic>(
              initialValue: _serverId,
              decoration:
                  const InputDecoration(labelText: 'Server (optional)'),
              items: [
                const DropdownMenuItem(
                    value: null, child: Text('Kein bestimmter Server')),
                for (final s in _servers)
                  DropdownMenuItem(
                    value: s['id'],
                    child: Text('${s['name']}'),
                  ),
              ],
              onChanged: (v) => setState(() => _serverId = v),
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: _body,
            maxLines: 5,
            maxLength: 10000,
            decoration: const InputDecoration(
                counterText: '', labelText: 'Nachricht'),
          ),
          const SizedBox(height: 16),
          AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _sending ? null : _send,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.send, size: 18), const SizedBox(width: 6), Text(_sending ? 'Sendet …' : 'Absenden')]),
            ),
        ],
      ),
    );
  }
}
