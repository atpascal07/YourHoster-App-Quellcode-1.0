import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/providers.dart';
import '../../core/utils/external.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';

String _specs(Map p) {
  final parts = <String>[
    if ((p['memory'] as num?) != null && p['memory'] != 0)
      '${_de((p['memory'] as num) / 1024, 1)} GB RAM',
    if ((p['cpu'] as num?) != null && p['cpu'] != 0)
      '${_de((p['cpu'] as num) / 100, 1)} vCores',
    if ((p['disk'] as num?) != null && p['disk'] != 0)
      '${((p['disk'] as num) / 1024).round()} GB Speicher',
    '${p['backups']} Backups',
    '${p['databases']} Datenbanken',
  ];
  return parts.join(' · ');
}

String _de(num v, int decimals) {
  final s = decimals > 0 ? v.toStringAsFixed(decimals) : '${v.round()}';
  return s.replaceAll('.', ',').replaceAll(RegExp(r',?0+$'), '')
      .replaceAll(',', ',');
}

/// Shop – `GET /shop` (Pakete, Blocker, Testserver).
class ShopScreen extends ConsumerStatefulWidget {
  const ShopScreen({super.key});

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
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
      final d = await ref.read(apiClientProvider).get('/shop');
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
            title: 'Server bestellen',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Server bestellen',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final blockers = ((_d['blockers'] as List?) ?? const []).map((x) => '$x').toSet();
    final test = _d['test'] as Map?;
    final plans = ((_d['plans'] as List?) ?? const []).cast<Map>();
    final freeLeft = (_d['free_left'] as num?)?.toInt() ?? 0;
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Server bestellen',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24),
          children: [
            Text('Monatlich, jederzeit kündbar. Mit PayPal oder Guthaben.',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            if (blockers.isNotEmpty)
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.warning_amber_outlined,
                            color: BrandColors.warning),
                        const SizedBox(width: 8),
                        const Expanded(
                            child: Text('Vor der ersten Bestellung')),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (blockers.contains('verify'))
                      const Text(
                          'Bestätige deine E-Mail-Adresse.'),
                    if (blockers.contains('billing'))
                      const Text('Trag deine Rechnungsadresse ein.'),
                    const SizedBox(height: 10),
                    if (blockers.contains('billing'))
                      AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () =>
                            context.push('/account/address'),
              label: 'Rechnungsadresse eintragen',
            ),
                    if (blockers.contains('verify')) ...[
                      const SizedBox(height: 6),
                      AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () async {
                          try {
                            final r = await ref
                                .read(apiClientProvider)
                                .post('/account/verify',
                                    body: <String, dynamic>{});
                            final msg = r.data['message'];
                            if (mounted) {
                              await showToast(
                                  context, (msg ?? 'OK').toString());
                            }
                          } on ApiError catch (e) {
                            if (mounted) {
                              await showToast(context, e.message,
                                  error: true);
                            }
                          }
                        },
              label: 'Bestätigungslink senden',
            ),
                    ],
                  ],
                ),
              ),
            if (test != null && blockers.isEmpty) ...[
              const SizedBox(height: 12),
              CardBox(
                child: Column(
                  children: [
                    Text(
                      'Erst testen: ${test['hours']} Stunden gratis',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Ein ${test['name']}-Server ohne Bezahlung. '
                      'Danach mit Guthaben behalten oder einfach '
                      'auslaufen lassen.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 13, color: BrandColors.muted),
                    ),
                    const SizedBox(height: 12),
                    AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () => context.push(
                          '/shop/plan/${test['plan']}?test=1'),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.rocket_launch, size: 18), const SizedBox(width: 6), const Text('Testserver starten')]),
            ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (plans.isEmpty)
              const EmptyBox(
                  icon: Icons.rocket_launch_outlined,
                  text: 'Gerade gibt es keine Pakete. Schau später '
                      'nochmal vorbei.')
            else
              for (final p in plans)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: CardBox(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text('${p['name']}',
                                      style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight:
                                              FontWeight.w700)),
                                  if ((p['description'] ?? '')
                                      .toString()
                                      .isNotEmpty)
                                    Text('${p['description']}',
                                        style: TextStyle(
                                            fontSize: 13,
                                            color: BrandColors.muted)),
                                ],
                              ),
                            ),
                            if (p['featured'] == true)
                              _badge('Beliebt', BrandColors.accent),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('${p['price']}',
                                style: const TextStyle(
                                    fontSize: 34,
                                    fontWeight: FontWeight.w800)),
                            if (p['free'] != true)
                              Padding(
                                padding: const EdgeInsets.only(
                                    left: 4, bottom: 6),
                                child: Text(' / Monat',
                                    style: TextStyle(
                                        color: BrandColors.muted)),
                              ),
                          ],
                        ),
                        if ((p['offer'] ?? '').toString().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: _badge(
                                '${p['offer']}'
                                '${p['first'] != null ? ' · erster Monat ${p['first']}' : ''}',
                                BrandColors.success),
                          ),
                        const SizedBox(height: 8),
                        Text(_specs(p),
                            style: TextStyle(
                                fontSize: 13,
                                color: BrandColors.muted,
                                height: 1.8)),
                        if ((p['yearly'] ?? '').toString().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'oder ${p['yearly']} im Jahr mit Guthaben '
                              '(−${_d['yearly_discount']} %)',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: BrandColors.muted),
                            ),
                          ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: blockers.isNotEmpty ||
                                    (p['free'] == true &&
                                        freeLeft < 1) ||
                                    (p['free'] != true &&
                                        _d['paypal'] != true &&
                                        _d['credit'] != true)
                                ? null
                                : () => context
                                    .push('/shop/plan/${p['id']}'),
              child: Text(p['free'] == true &&
                                    freeLeft < 1
                                ? 'Gratis-Server schon vergeben'
                                : 'Auswählen'),
            ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String text, Color color) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .15),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color)),
      );
}

/// Paket konfigurieren & bestellen – `GET/POST /shop/{id}`,
/// `GET /shop/{id}/coupon`.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key, required this.planId, this.test = false});

  final String planId;
  final bool test;

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  Map<String, dynamic> _d = const {};
  Map<String, dynamic> _shop = const {};
  bool _loading = true;
  bool _busy = false;
  Object? _error;

  late final TextEditingController _name;
  late final TextEditingController _coupon;
  String? _eggId;
  String? _nodeId;
  String? _pay;
  bool _terms = false;
  String? _couponMsg;
  bool _couponOk = false;
  String? _first;
  String? _monthly;
  final Map<String, TextEditingController> _env = {};

  String get id => widget.planId;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
    _coupon = TextEditingController();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _coupon.dispose();
    for (final c in _env.values) {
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
      final api = ref.read(apiClientProvider);
      final d = await api
          .get('/shop/$id${widget.test ? '?test=1' : ''}');
      final shop = await api.get('/shop');
      if (!mounted) return;
      final games = (d.data['games'] as List?) ?? const [];
      final locations = (d.data['locations'] as List?) ?? const [];
      final p = (d.data['plan'] as Map?) ?? const {};
      setState(() {
        _d = d.data;
        _shop = shop.data;
        _eggId = games.isNotEmpty ? '${games.first['id']}' : null;
        _nodeId =
            locations.isNotEmpty ? '${locations.first['id']}' : null;
        _pay = p['paypal'] == true ? 'paypal' : 'credit_month';
        _first = '${p['first'] ?? p['price'] ?? ''}';
        _monthly = p['free'] == true
            ? 'Kostenlos'
            : 'danach ${p['price']} pro Monat';
        _loading = false;
      });
      _renderEnv();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  /// Spiel-Variablen neu aufbauen (wie renderVars() der Alt-App).
  void _renderEnv() {
    final games = ((_d['games'] as List?) ?? const []).cast<Map>();
    final g = games
        .where((x) => '${x['id']}' == _eggId)
        .cast<Map?>()
        .firstWhere((x) => x != null, orElse: () => null);
    final old = {for (final e in _env.entries) e.key: e.value.text};
    for (final c in _env.values) {
      c.dispose();
    }
    _env.clear();
    for (final v in ((g?['variables'] as List?) ?? const [])) {
      final rules = '${v['rules'] ?? ''}';
      final m = RegExp(r'in:([^|]+)').firstMatch(rules);
      final key = 'env.${v['env']}';
      final ctrl = TextEditingController(
          text: old[key] ?? '${v['default'] ?? ''}');
      _env[key] = ctrl;
      // Select-Optionen merken:
      if (m != null) {
        _envOptions[key] = m.group(1)!.split(',');
      } else {
        _envOptions.remove(key);
      }
    }
  }

  final Map<String, List<String>> _envOptions = {};

  void _syncPay() {
    final p = (_d['plan'] as Map?) ?? const {};
    final credit = _pay != 'paypal';
    setState(() {
      if (_pay == 'credit_year') {
        _first = '${p['yearly']}';
        _monthly = 'für 12 Monate, danach automatisch aus dem Guthaben';
      } else {
        _first = (p['first'] != null && !credit)
            ? '${p['first']}'
            : '${p['price']}';
        _monthly = credit
            ? 'pro Monat, automatisch aus dem Guthaben'
            : 'danach ${p['price']} pro Monat';
      }
    });
  }

  Future<void> _checkCoupon() async {
    final code = _coupon.text.trim();
    if (code.isEmpty) return;
    try {
      final r = await ref.read(apiClientProvider)
          .get('/shop/$id/coupon?code=${Uri.encodeComponent(code)}');
      setState(() {
        _couponOk = r.data['ok'] == true;
        _couponMsg = '${r.data['message'] ?? ''}';
        if (_couponOk) {
          _first = '${r.data['first']}';
          _monthly = 'danach ${r.data['monthly']} pro Monat';
        }
      });
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  Future<void> _submit() async {
    final p = (_d['plan'] as Map?) ?? const {};
    final credit = _pay != 'paypal';
    final body = <String, dynamic>{
      'server_name': _name.text.trim(),
      'egg_id': int.tryParse(_eggId ?? ''),
      'node_id': int.tryParse(_nodeId ?? ''),
      'coupon': (p['free'] == true || widget.test || credit)
          ? null
          : (_coupon.text.trim().isEmpty ? null : _coupon.text.trim()),
      'terms': _terms || _shop['terms'] == null,
      'env': {
        for (final e in _env.entries)
          e.key.substring(4): e.value.text,
      },
    };
    if (_pay != null) body['pay'] = _pay;
    if (widget.test) body['test'] = 1;
    setState(() => _busy = true);
    try {
      final r = await ref
          .read(apiClientProvider)
          .post('/shop/$id', body: body);
      if (r.data['pay'] == true) {
        final url = '${r.data['url'] ?? ''}';
        if (url.isNotEmpty) await openExternal(url);
        if (!mounted) return;
        context.go('/billing');
        await showActionsSheet(
          context,
          title: 'Bezahlung bei PayPal',
          subtitle: 'Schließ die Zahlung im Browser ab. Danach wird '
              'dein Server automatisch eingerichtet, das dauert etwa '
              'eine Minute.',
          actions: [
            SheetAction(
              icon: Icons.check_circle_outline,
              label: 'Fertig, Status prüfen',
              onTap: () => context.go('/services'),
            ),
            SheetAction(
              icon: Icons.open_in_new,
              label: 'PayPal nochmal öffnen',
              onTap: () => openExternal(url),
            ),
          ],
        );
      } else {
        final msg = r.data['message'];
        if (mounted) await showToast(context, (msg ?? 'OK').toString());
        if (mounted) context.go('/services');
      }
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Paket',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Paket',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final p = (_d['plan'] as Map?) ?? const {};
    final games = ((_d['games'] as List?) ?? const []).cast<Map>();
    final locations =
        ((_d['locations'] as List?) ?? const []).cast<Map>();
    if (locations.isEmpty) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            titleWidget: Text('${p['name'] ?? 'Paket'}'),
          ),
        body: const EmptyBox(
            icon: Icons.dns_outlined,
            text: 'Gerade ist an keinem Standort Platz für dieses '
                'Paket. Bitte melde dich beim Support.'),
      );
    }
    final credit = _pay != 'paypal';
    final showPay = p['free'] != true && !widget.test && p['credit'] == true;
    final showCoupon = p['free'] != true && !widget.test;
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            titleWidget: Text('${p['name'] ?? 'Paket'}'),
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24),
          children: [
            Text(
              '${p['price']}'
              '${p['free'] == true ? '' : ' pro Monat'} · '
              '${_specs(p).split(' · ').take(3).join(' · ')}',
              style: TextStyle(color: BrandColors.muted),
            ),
            const SizedBox(height: 12),
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _name,
                    maxLength: 60,
                    decoration: const InputDecoration(
                      counterText: '',
                      labelText: 'Name deines Servers',
                      hintText: 'z. B. Survival mit Freunden',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _eggId,
                    decoration: const InputDecoration(labelText: 'Spiel'),
                    items: [
                      for (final g in games)
                        DropdownMenuItem(
                            value: '${g['id']}', child: Text('${g['name']}')),
                    ],
                    onChanged: (v) => setState(() {
                      _eggId = v;
                      _renderEnv();
                    }),
                  ),
                  const SizedBox(height: 10),
                  for (final e in _env.entries) ...[
                    if (_envOptions.containsKey(e.key))
                      DropdownButtonFormField<String>(
                        initialValue: e.value.text.isEmpty
                            ? null
                            : e.value.text,
                        decoration: InputDecoration(
                          labelText: _envLabel(e.key),
                        ),
                        items: [
                          for (final o in _envOptions[e.key]!)
                            DropdownMenuItem(
                                value: o, child: Text(o)),
                        ],
                        onChanged: (v) => e.value.text = v ?? '',
                      )
                    else
                      TextField(
                        controller: e.value,
                        decoration: InputDecoration(
                          labelText: _envLabel(e.key),
                        ),
                      ),
                    const SizedBox(height: 10),
                  ],
                  if (locations.length > 1) ...[
                    DropdownButtonFormField<String>(
                      initialValue: _nodeId,
                      decoration:
                          const InputDecoration(labelText: 'Standort'),
                      items: [
                        for (final l in locations)
                          DropdownMenuItem(
                              value: '${l['id']}',
                              child: Text('${l['name']}')),
                      ],
                      onChanged: (v) => setState(() => _nodeId = v),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (showPay) ...[
                    DropdownButtonFormField<String>(
                      initialValue: _pay,
                      decoration: InputDecoration(
                        labelText:
                            'Bezahlen mit · dein Guthaben: ${_shop['balance']}',
                      ),
                      items: [
                        if (p['paypal'] == true)
                          const DropdownMenuItem(
                              value: 'paypal',
                              child: Text('PayPal, monatlich')),
                        DropdownMenuItem(
                            value: 'credit_month',
                            child: Text(
                                'Guthaben, monatlich (${p['price']})')),
                        if ((p['yearly'] ?? '').toString().isNotEmpty)
                          DropdownMenuItem(
                              value: 'credit_year',
                              child: Text(
                                  'Guthaben, jährlich (${p['yearly']}, −${_shop['yearly_discount']} %)')),
                      ],
                      onChanged: (v) {
                        setState(() => _pay = v);
                        _syncPay();
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (showCoupon && !credit) ...[
                    TextField(
                      controller: _coupon,
                      autocorrect: false,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Gutscheincode (optional)',
                      ),
                      onSubmitted: (_) => _checkCoupon(),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _couponMsg ?? '',
                            style: TextStyle(
                              fontSize: 12,
                              color: _couponOk
                                  ? BrandColors.success
                                  : BrandColors.error,
                            ),
                          ),
                        ),
                        AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _checkCoupon,
              label: 'Prüfen',
            ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  CardBox(
                    child: Column(
                      children: [
                        Text('Erster Monat',
                            style: TextStyle(
                                fontSize: 12, color: BrandColors.muted)),
                        const SizedBox(height: 4),
                        Text(
                          widget.test ? 'Gratis' : (_first ?? ''),
                          style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.test
                              ? 'Endet nach der Testzeit von selbst'
                              : (_monthly ?? ''),
                          style: TextStyle(
                              fontSize: 12, color: BrandColors.muted),
                        ),
                      ],
                    ),
                  ),
                  if (_shop['terms'] != null) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: GestureDetector(
                        onTap: () =>
                            openExternal('${_shop['terms']}'),
                        child: Text(
                          'Ich akzeptiere die AGB',
                          style: TextStyle(
                            decoration: TextDecoration.underline,
                            color: BrandColors.accentText,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      value: _terms,
                      onChanged: (v) => setState(() => _terms = v),
                    ),
                  ],
                  const SizedBox(height: 8),
                  AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _busy ? null : _submit,
              child: Text(_busy
                        ? 'Bestellt …'
                        : widget.test
                            ? 'Testserver starten'
                            : p['free'] == true
                                ? 'Gratis-Server erstellen'
                                : credit
                                    ? 'Mit Guthaben zahlen'
                                    : 'Weiter zu PayPal'),
            ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _envLabel(String key) {
    final games = ((_d['games'] as List?) ?? const []).cast<Map>();
    final g = games
        .where((x) => '${x['id']}' == _eggId)
        .cast<Map?>()
        .firstWhere((x) => x != null, orElse: () => null);
    final envKey = key.substring(4);
    for (final v in ((g?['variables'] as List?) ?? const [])) {
      if ('${v['env']}' == envKey) {
        final desc = '${v['description'] ?? ''}';
        return desc.isEmpty
            ? '${v['name']}'
            : '${v['name']} · $desc';
      }
    }
    return envKey;
  }
}

/// Paket wechseln – `GET/POST /billing/{id}/change`.
class ChangePlanScreen extends ConsumerStatefulWidget {
  const ChangePlanScreen({super.key, required this.subId});

  final String subId;

  @override
  ConsumerState<ChangePlanScreen> createState() =>
      _ChangePlanScreenState();
}

class _ChangePlanScreenState extends ConsumerState<ChangePlanScreen> {
  Map<String, dynamic> _d = const {};
  bool _loading = true;
  Object? _error;

  String get id => widget.subId;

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
          await ref.read(apiClientProvider).get('/billing/$id/change');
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
            title: 'Paket wechseln',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Paket wechseln',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final plans = ((_d['plans'] as List?) ?? const []).cast<Map>();
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Paket wechseln',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24),
          children: [
            Text('Aktuell: ${_d['current'] ?? ''}',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            if (plans.isEmpty)
              const EmptyBox(
                  icon: Icons.layers_outlined,
                  text: 'Für dieses Spiel gibt es gerade kein anderes '
                      'Paket.')
            else
              for (final p in plans)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: CardBox(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${p['name']}',
                            style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Text(
                          '${p['price']}'
                          '${p['free'] == true ? '' : ' / Monat'}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(_specs(p),
                            style: TextStyle(
                                fontSize: 13,
                                color: BrandColors.muted)),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () async {
                              final r = await askDialog(
                                context,
                                title: 'Zu „${p['name']}“ wechseln?',
                                text: p['free'] == true
                                    ? 'Die neuen Werte gelten sofort.'
                                    : 'PayPal fragt dich nach der '
                                        'Bestätigung des neuen Betrags. '
                                        'Die neuen Werte gelten, sobald '
                                        'PayPal bestätigt.',
                                fields: const [],
                                button: 'Wechseln',
                                submit: (v) => ref
                                    .read(apiClientProvider)
                                    .post('/billing/$id/change',
                                        body: {'plan_id': p['id']}),
                              );
                              if (r == null) return;
                              final url = r.data['url'];
                              if (url != null) {
                                await openExternal(url.toString());
                                if (mounted) {
                                  await showToast(context,
                                      'Bestätige den Wechsel bei PayPal.');
                                }
                              }
                              if (mounted) context.pop();
                            },
              label: 'Wechseln',
            ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
