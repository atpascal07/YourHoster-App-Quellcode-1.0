import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/providers.dart';
import '../../core/utils/external.dart';
import '../../core/utils/links.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';

/// Minimaler HTML-Renderer für Hilfe-Artikel und Changelog
/// (Absätze, Zeilenumbrüche, Listen, Links, fett/kursiv).
List<InlineSpan> htmlSpans(String html, {void Function(String url)? onLink}) {
  var s = html
      .replaceAll(
          RegExp(r'<(script|style)[\s\S]*?</\1>', caseSensitive: false), '')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(
          RegExp(r'</(p|div|li|h[1-6]|tr|ul|ol|table)>', caseSensitive: false),
          '\n')
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
      .replaceAll(
          RegExp(r'<h[1-6][^>]*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<strong>|<b>', caseSensitive: false), '\x01B\x01')
      .replaceAll(RegExp(r'</strong>|</b>', caseSensitive: false), '\x02')
      .replaceAll(RegExp(r'<em>|<i>', caseSensitive: false), '\x01I\x01')
      .replaceAll(RegExp(r'</em>|</i>', caseSensitive: false), '\x02');

  // Links zuerst extrahieren (URL im Marker sichern).
  s = s.replaceAllMapped(
    RegExp(r'<a[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>',
        caseSensitive: false),
    (m) => '\x03${m[1]}\x04${_strip(m[2] ?? '')}\x03',
  );
  s = _strip(s);
  s = _decode(s);

  final spans = <InlineSpan>[];
  var bold = false;
  var italic = false;
  final buf = StringBuffer();

  void flush() {
    if (buf.isEmpty) return;
    spans.add(TextSpan(
      text: buf.toString(),
      style: TextStyle(
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      ),
    ));
    buf.clear();
  }

  final parts = s.split(RegExp('(\x01|\x02|\x03)'));
  var expectingUrl = false;
  var url = '';
  for (final part in parts) {
    if (part.isEmpty) continue;
    if (part == '\x01') {
      flush();
      continue;
    }
    if (part == '\x02') {
      flush();
      bold = false;
      italic = false;
      continue;
    }
    if (part == '\x03') {
      flush();
      if (!expectingUrl) {
        expectingUrl = true;
        url = '';
      } else {
        expectingUrl = false;
        final target = url;
        spans.add(TextSpan(
          text: buf.isEmpty ? target : buf.toString(),
          style: TextStyle(
            color: BrandColors.accentText,
            decoration: TextDecoration.underline,
          ),
          recognizer: onLink == null
              ? null
              : (TapGestureRecognizer()
                ..onTap = () => onLink(target)),
        ));
        buf.clear();
      }
      continue;
    }
    if (expectingUrl) {
      url += part;
      continue;
    }
    if (part == 'B' || part == 'I') {
      if (part == 'B') bold = true;
      if (part == 'I') italic = true;
      continue;
    }
    buf.write(part);
  }
  flush();
  return spans;
}

String _strip(String h) => h.replaceAll(RegExp(r'<[^>]+>'), '');

String _decode(String h) => h
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&nbsp;', ' ')
    .replaceAll(RegExp(r'\n{3,}'), '\n\n');

/// Hilfe-Center – `GET /help`, Suche.
class HelpScreen extends ConsumerStatefulWidget {
  const HelpScreen({super.key});

  @override
  ConsumerState<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends ConsumerState<HelpScreen> {
  List<dynamic> _groups = const [];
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
      final q = _q.text.trim();
      final d = await ref.read(apiClientProvider).get(
          '/help${q.isEmpty ? '' : '?q=${Uri.encodeComponent(q)}'}');
      if (!mounted) return;
      setState(() {
        _groups = (d.data['groups'] as List?) ?? const [];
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
            title: 'Hilfe-Center',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Anleitungen und häufige Fragen',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _q,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                        hintText: 'Wobei brauchst du Hilfe?'),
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
            const SizedBox(height: 8),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              FailureView(error: _error, retry: _load)
            else if (_groups.isEmpty) ...[
              const EmptyBox(
                  icon: Icons.description_outlined,
                  text: 'Nichts gefunden. Schreib uns einfach ein '
                      'Ticket.'),
              AdaptiveButton(
              onPressed: () => context.push('/support/ticket-new'),
              label: 'Ticket erstellen',
              style: AdaptiveButtonStyle.glass,
            ),
            ]
            else
              for (final g in _groups)
                Builder(builder: (context) {
                  final group = g as Map;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionTitle('${group['category']}'),
                      CardBox(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (final raw
                                in ((group['articles'] as List?) ??
                                    const []))
                              Builder(builder: (context) {
                                final a = raw as Map;
                                return ListTile(
                                  leading: const Icon(
                                      Icons.description_outlined,
                                      size: 20),
                                  title: Text('${a['title']}',
                                      style: const TextStyle(
                                          fontWeight:
                                              FontWeight.w600)),
                                  subtitle: (a['excerpt'] ?? '')
                                          .toString()
                                          .isEmpty
                                      ? null
                                      : Text('${a['excerpt']}',
                                          maxLines: 2,
                                          overflow:
                                              TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontSize: 12,
                                              color:
                                                  BrandColors.muted)),
                                  trailing: const Icon(
                                      Icons.chevron_right),
                                  onTap: () => context
                                      .push('/support/help/${a['id']}'),
                                );
                              }),
                          ],
                        ),
                      ),
                    ],
                  );
                }),
          ],
        ),
      ),
    );
  }
}

/// Hilfe-Artikel – `GET /help/{id}`.
class ArticleScreen extends ConsumerStatefulWidget {
  const ArticleScreen({super.key, required this.articleId});

  final String articleId;

  @override
  ConsumerState<ArticleScreen> createState() => _ArticleScreenState();
}

class _ArticleScreenState extends ConsumerState<ArticleScreen> {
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
      final d = await ref
          .read(apiClientProvider)
          .get('/help/${widget.articleId}');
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
            title: 'Hilfe',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Hilfe',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final spans = htmlSpans('${_d['html'] ?? ''}',
        onLink: (u) => openPanelLink(context, ref, u));
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Hilfe',
          ),
      body: ListView(
        padding: glassListPadding(context, top: 8, bottom: 24, hasTabBar: true),
        children: [
          Text('${_d['title'] ?? ''}',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800)),
          if ((_d['excerpt'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('${_d['excerpt']}',
                style: TextStyle(color: BrandColors.muted)),
          ],
          const SizedBox(height: 12),
          CardBox(
            child: SelectableText.rich(
              TextSpan(style: const TextStyle(fontSize: 15), children: spans),
            ),
          ),
          const SizedBox(height: 18),
          Center(
              child: Text('Noch Fragen?',
                  style: TextStyle(color: BrandColors.muted))),
          const SizedBox(height: 8),
          AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () => context.push('/support/ticket-new'),
              label: 'Ticket erstellen',
            ),
        ],
      ),
    );
  }
}

/// Neuigkeiten – `GET /changelog`.
class ChangelogScreen extends ConsumerStatefulWidget {
  const ChangelogScreen({super.key});

  @override
  ConsumerState<ChangelogScreen> createState() =>
      _ChangelogScreenState();
}

class _ChangelogScreenState extends ConsumerState<ChangelogScreen> {
  List<dynamic> _entries = const [];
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
      final d = await ref.read(apiClientProvider).get('/changelog');
      if (!mounted) return;
      setState(() {
        _entries = (d.data['entries'] as List?) ?? const [];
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
            title: 'Neuigkeiten',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Neuigkeiten',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Neuigkeiten',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Was sich bei Your Hoster geändert hat',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            if (_entries.isEmpty)
              const EmptyBox(
                  icon: Icons.newspaper_outlined,
                  text: 'Noch keine Einträge.')
            else
              for (final raw in _entries)
                Builder(builder: (context) {
                  final e = raw as Map;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: CardBox(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              if ((e['version'] ?? '')
                                  .toString()
                                  .isNotEmpty)
                                'Version ${e['version']}',
                              '${e['date']}',
                            ].join(' · '),
                            style: TextStyle(
                                fontSize: 12, color: BrandColors.muted),
                          ),
                          const SizedBox(height: 4),
                          Text('${e['title']}',
                              style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          SelectableText.rich(TextSpan(
                            style: const TextStyle(fontSize: 14),
                            children: htmlSpans('${e['html'] ?? ''}',
                                onLink: openExternal),
                          )),
                        ],
                      ),
                    ),
                  );
                }),
          ],
        ),
      ),
    );
  }
}
