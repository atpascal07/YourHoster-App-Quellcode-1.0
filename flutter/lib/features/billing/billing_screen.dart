import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_error.dart';
import 'package:flutter/services.dart';
import '../../core/providers.dart';
import '../../core/utils/external.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';

/// Tab „Finanzen“ – Abos, Guthaben, Rechnungen
/// (`GET /billing` + `GET /wallet`) wie `billingScreen()` der Alt-App.
class BillingScreen extends ConsumerStatefulWidget {
  const BillingScreen({super.key});

  @override
  ConsumerState<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends ConsumerState<BillingScreen> {
  Map<String, dynamic> _d = const {};
  Map<String, dynamic>? _wallet;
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
      final api = ref.read(apiClientProvider);
      final d = await api.get('/billing');
      Map<String, dynamic>? w;
      try {
        w = (await api.get('/wallet')).data;
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _d = d.data;
        _wallet = w;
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

  Color _statusColor(String s) => switch (s) {
        'active' => BrandColors.success,
        'suspended' => BrandColors.error,
        'cancelled' => BrandColors.warning,
        'provisioning' || 'frozen' => BrandColors.accent,
        _ => BrandColors.muted,
      };

  void _payMissing() {
    showActionsSheet(
      context,
      title: 'Zahlung fehlt',
      subtitle: 'PayPal konnte die letzte Monatszahlung nicht abbuchen. '
          'Prüf in PayPal unter „Automatische Zahlungen“, ob das '
          'Zahlungsmittel noch stimmt. Sobald PayPal zahlt, läuft dein '
          'Server wieder von selbst.',
      actions: [
        SheetAction(
          icon: Icons.open_in_new,
          label: 'PayPal öffnen',
          onTap: () =>
              openExternal('https://www.paypal.com/myaccount/autopay/'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _d.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _d.isEmpty) {
      return FailureView(error: _error, retry: _load);
    }
    final subs = ((_d['subscriptions'] as List?) ?? const []).cast<Map>();
    final invoices = ((_d['invoices'] as List?) ?? const []).cast<Map>();
    final w = _wallet;
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: '',
            actions: [
              AdaptiveAppBarAction(
                iosSymbol: 'plus.circle',
                icon: Icons.add_circle_outline,
                onPressed: () => context.push('/soon/shop'), label: 'Server bestellen',
              ),
            ],
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text(
              'Finanzen',
              style: Theme.of(context)
                  .textTheme
                  .headlineLarge
                  ?.copyWith(fontWeight: FontWeight.w800, fontSize: 32),
            ),
            Text(
              'Abos, Guthaben und Rechnungen',
              style: Theme.of(context)
                  .textTheme
                  .bodyLarge
                  ?.copyWith(color: BrandColors.muted),
            ),
            const SizedBox(height: 14),
            if (w != null) ...[
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Guthaben',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    const SizedBox(height: 4),
                    Text(
                      '${w['balance'] ?? ''}',
                      style: const TextStyle(
                          fontSize: 30, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () =>
                                context.push('/billing/wallet'),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.add, size: 18), const SizedBox(width: 6), const Text('Aufladen')]),
            ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () =>
                                context.push('/billing/wallet'),
              label: 'Gutscheine & Freunde',
            ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
            ],
            const SectionTitle('Abos'),
            if (subs.isEmpty)
              const CardBox(
                child: EmptyBox(
                    icon: Icons.credit_card, text: 'Noch keine Abos.'),
              )
            else
              for (final s in subs) _subCard(s),
            const SectionTitle('Rechnungen'),
            if (invoices.isEmpty)
              const CardBox(
                child: EmptyBox(
                    icon: Icons.receipt_long_outlined,
                    text: 'Noch keine Rechnungen.'),
              )
            else
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final inv in invoices)
                      ListTile(
                        leading: const Icon(Icons.receipt_long_outlined,
                            size: 20),
                        title: Text('${inv['number']}'),
                        subtitle: Text('${inv['date']}',
                            style: TextStyle(
                                fontSize: 12, color: BrandColors.muted)),
                        trailing: Text(
                          inv['free'] == true
                              ? 'Kostenlos'
                              : '${inv['amount']}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700),
                        ),
                        onTap: () async {
                          try {
                            final r = await ref
                                .read(apiClientProvider)
                                .get('/invoices/${inv['id']}/link');
                            final url = r.data['url'];
                            if (url != null) {
                              openExternal(url.toString());
                            }
                          } on ApiError catch (e) {
                            if (mounted) {
                              await showToast(context, e.message,
                                  error: true);
                            }
                          }
                        },
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _subCard(Map s) {
    final status = '${s['status']}';
    final manageable = [
      'active',
      'suspended',
      'frozen',
      'cancelled',
    ].contains(status);
    return Padding(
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${s['server']}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16)),
                      if ((s['plan'] ?? '').toString().isNotEmpty)
                        Text('${s['plan']}',
                            style: TextStyle(
                                fontSize: 13, color: BrandColors.muted)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _statusColor(status).withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${s['status_label']}',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _statusColor(status)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Monatlich',
                          style: TextStyle(
                              fontSize: 11, color: BrandColors.muted)),
                      Text('${s['monthly']}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 18)),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status == 'cancelled'
                            ? 'Läuft bis'
                            : 'Bezahlt bis',
                        style: TextStyle(
                            fontSize: 11, color: BrandColors.muted),
                      ),
                      Text('${s['paid_until'] ?? '–'}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 18)),
                    ],
                  ),
                ),
              ],
            ),
            if (manageable) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () => context.push('/billing/manage/${s['id']}'),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.settings, size: 18), const SizedBox(width: 6), Text(s['test'] == true
                      ? 'Server behalten'
                      : 'Verwalten')]),
            ),
              ),
            ],
            if (status == 'suspended') ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _payMissing,
              label: 'Zahlung prüfen',
            ),
              ),
            ],
            if (status == 'frozen') ...[
              const SizedBox(height: 8),
              Text(
                'Eingefroren · ${s['frozen_left'] ?? ''} Restlaufzeit '
                'gespeichert',
                style: TextStyle(fontSize: 12, color: BrandColors.muted),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () async {
                    try {
                      final r = await ref.read(apiClientProvider).post(
                          '/billing/${s['id']}/unfreeze',
                          body: <String, dynamic>{});
                      final msg = r.data['message'];
                      if (mounted) {
                        await showToast(
                            context, (msg ?? 'OK').toString());
                      }
                      _load();
                    } on ApiError catch (e) {
                      if (mounted) {
                        await showToast(context, e.message, error: true);
                      }
                    }
                  },
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.play_arrow, size: 18), const SizedBox(width: 6), const Text('Wieder starten')]),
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
// Guthaben – `GET /wallet`, `POST /wallet/topup|giftcard|wallet-redeem`
// ---------------------------------------------------------------------------
class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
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
      final d = await ref.read(apiClientProvider).get('/wallet');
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

  /// Zahlungsmittel-Wahl (wie `via()` der Alt-App).
  Future<String?> _via() async {
    final paypal = _d['paypal'] == true;
    final stripe = _d['stripe'] == true;
    if (!paypal && !stripe) return stripe ? 'stripe' : 'paypal';
    if (paypal && !stripe) return 'paypal';
    if (stripe && !paypal) return 'stripe';
    String? picked;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Text('Wie möchtest du zahlen?',
                  style:
                      TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            ListTile(
              leading: const Icon(Icons.paypal_outlined),
              title: const Text('PayPal',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () {
                picked = 'paypal';
                Navigator.of(ctx).pop();
              },
            ),
            ListTile(
              leading: const Icon(Icons.credit_card),
              title: const Text('Karte, Apple Pay, EPS …',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () {
                picked = 'stripe';
                Navigator.of(ctx).pop();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    return picked;
  }

  Future<void> _start(String kind, Map<String, dynamic> v) async {
    final how = await _via();
    if (how == null) return;
    try {
      final r = await ref
          .read(apiClientProvider)
          .post('/wallet/$kind', body: {...v, 'via': how});
      final url = r.data['url'];
      if (url != null) await openExternal(url.toString());
      if (!mounted) return;
      await showActionsSheet(
        context,
        title: 'Bezahlung im Browser',
        subtitle: 'Schließ die Zahlung im Browser ab und komm dann '
            'zurück. Das Guthaben ist danach sofort da.',
        actions: [
          SheetAction(
            icon: Icons.refresh,
            label: 'Fertig, aktualisieren',
            onTap: _load,
          ),
        ],
      );
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Guthaben',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Guthaben',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final refInfo = (_d['ref'] as Map?) ?? const {};
    final amounts =
        ((_d['amounts'] as List?) ?? const []).map((a) => '$a').toList();
    final cards = ((_d['cards'] as List?) ?? const []).cast<Map>();
    final history = ((_d['history'] as List?) ?? const []).cast<Map>();
    final canPay = _d['paypal'] == true || _d['stripe'] == true;
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Guthaben',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Abos mit Guthaben zahlen, Gutscheine, Freunde '
                'einladen.',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Dein Guthaben',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted)),
                  const SizedBox(height: 4),
                  Text('${_d['balance'] ?? ''}',
                      style: const TextStyle(
                          fontSize: 34, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  if (canPay)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final a in amounts)
                          ActionChip(
                            label: Text('$a €'),
                            onPressed: () => _start('topup',
                                {'amount': num.tryParse(a) ?? a}),
                          ),
                        ActionChip(
                          label: const Text('Anderer Betrag'),
                          onPressed: () => askDialog(
                            context,
                            title: 'Guthaben aufladen',
                            text: 'Mindestens ${_d['min']} €.',
                            fields: const [
                              AskField('amount', 'Betrag in €',
                                  type: 'number', value: '10'),
                            ],
                            button: 'Weiter',
                            submit: _startReturn,
                          ),
                        ),
                      ],
                    )
                  else
                    Text('Aufladen ist gerade nicht möglich.',
                        style: TextStyle(
                            fontSize: 13, color: BrandColors.muted)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            CardBox(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.star_outline, size: 20),
                    title: const Text('Gutschein einlösen',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('Code von einer Gutscheinkarte',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final r = await askDialog(
                        context,
                        title: 'Gutschein einlösen',
                        fields: const [AskField('code', 'Code')],
                        button: 'Einlösen',
                        submit: (v) => ref.read(apiClientProvider).post(
                            '/wallet-redeem',
                            body: {'code': v['code']}),
                      );
                      if (r != null) _load();
                    },
                  ),
                  if (canPay)
                    ListTile(
                      leading: const Icon(Icons.card_giftcard, size: 20),
                      title: const Text('Gutschein verschenken',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                          'Guthaben für den Server eines Freundes',
                          style: TextStyle(
                              fontSize: 12, color: BrandColors.muted)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final r = await askDialog(
                          context,
                          title: 'Gutschein verschenken',
                          text: 'Du bekommst den Code per E-Mail, auf '
                              'Wunsch geht er auch direkt an deinen '
                              'Freund.',
                          fields: const [
                            AskField('amount', 'Wert in €',
                                type: 'number', value: '25'),
                            AskField('recipient',
                                'E-Mail des Freundes (optional)',
                                type: 'email'),
                            AskField('message', 'Nachricht (optional)'),
                          ],
                          button: 'Weiter',
                          submit: (v) => _giftStart(v),
                        );
                        if (r != null) _load();
                      },
                    ),
                ],
              ),
            ),
            const SectionTitle('Freunde einladen'),
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    refInfo['has_bonus'] == true
                        ? 'Dein Freund bekommt ${refInfo['welcome'] ?? ''}, '
                            'du ${refInfo['bonus'] ?? ''}, sobald er einen '
                            'Server bezahlt.'
                        : 'Teile deinen Link.',
                    style: TextStyle(
                        fontSize: 13, color: BrandColors.muted),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${refInfo['link'] ?? ''}',
                    style: const TextStyle(
                        fontFamily: 'monospace', fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () async {
                            await Clipboard.setData(ClipboardData(
                                text: '${refInfo['link'] ?? ''}'));
                            if (mounted) {
                              await showToast(context, 'Kopiert');
                            }
                          },
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.send, size: 18), const SizedBox(width: 6), const Text('Teilen')]),
            ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () async {
                            await Clipboard.setData(ClipboardData(
                                text: '${refInfo['link'] ?? ''}'));
                            if (mounted) {
                              await showToast(context, 'Kopiert');
                            }
                          },
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.copy, size: 18), const SizedBox(width: 6), const Text('Kopieren')]),
            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Registriert',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: BrandColors.muted)),
                            Text('${refInfo['count'] ?? 0}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 18)),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Verdient',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: BrandColors.muted)),
                            Text('${refInfo['earned'] ?? ''}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 18)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (cards.isNotEmpty) ...[
              const SectionTitle('Deine Gutscheine'),
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final c in cards)
                      ListTile(
                        leading:
                            const Icon(Icons.star_outline, size: 20),
                        title: Text('${c['code']}',
                            style: const TextStyle(
                                fontFamily: 'monospace')),
                        subtitle: Text(
                          [
                            '${c['amount']}',
                            c['open'] == true
                                ? 'gültig bis ${c['until'] ?? ''}'
                                : 'eingelöst',
                          ].join(' · '),
                          style: TextStyle(
                              fontSize: 12, color: BrandColors.muted),
                        ),
                        enabled: c['open'] == true,
                        trailing: c['open'] == true
                            ? const Icon(Icons.copy, size: 18)
                            : null,
                        onTap: c['open'] == true
                            ? () async {
                                await Clipboard.setData(ClipboardData(
                                    text: '${c['code']}'));
                                if (mounted) {
                                  await showToast(context, 'Kopiert');
                                }
                              }
                            : null,
                      ),
                  ],
                ),
              ),
            ],
            const SectionTitle('Verlauf'),
            if (history.isEmpty)
              const CardBox(
                child: EmptyBox(
                  icon: Icons.credit_card,
                  text: 'Noch keine Bewegungen. Lade auf, lös einen '
                      'Gutschein ein oder lad Freunde ein.',
                ),
              )
            else
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final t in history)
                      ListTile(
                        title: Text('${t['label']}'),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if ((t['note'] ?? '').toString().isNotEmpty)
                              Text('${t['note']}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: BrandColors.muted)),
                            Text('${t['date']}',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: BrandColors.muted)),
                          ],
                        ),
                        trailing: Text(
                          '${t['amount']}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: t['plus'] == true
                                ? BrandColors.success
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Hilfen für askDialog-Submit (starten die Zahlung im Browser).
  Future<ApiResult> _startReturn(Map<String, dynamic> v) async {
    final amount = double.tryParse('${v['amount']}'.replaceAll(',', '.')) ?? 0;
    await _start('topup', {'amount': amount});
    return const ApiResult(200, {});
  }

  Future<ApiResult> _giftStart(Map<String, dynamic> v) async {
    final amount = double.tryParse('${v['amount']}'.replaceAll(',', '.')) ?? 0;
    await _start('giftcard', {
      'amount': amount,
      'recipient':
          ((v['recipient'] ?? '') as String).isEmpty ? null : v['recipient'],
      'message':
          ((v['message'] ?? '') as String).isEmpty ? null : v['message'],
    });
    return const ApiResult(200, {});
  }
}

// ---------------------------------------------------------------------------
// Abo verwalten – `GET /plans/{id}` + Settings/Pay/Cancel/Freeze …
// ---------------------------------------------------------------------------
class ManageScreen extends ConsumerStatefulWidget {
  const ManageScreen({super.key, required this.subId});

  final String subId;

  @override
  ConsumerState<ManageScreen> createState() => _ManageScreenState();
}

class _ManageScreenState extends ConsumerState<ManageScreen> {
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
      final d = await ref.read(apiClientProvider).get('/plans/$id');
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

  Future<void> _call(String path, String method,
      {Map<String, dynamic>? payload}) async {
    try {
      final api = ref.read(apiClientProvider);
      final r = switch (method) {
        'PUT' => await api.put('/plans/$id/$path', body: payload ?? {}),
        _ => await api.post('/plans/$id/$path', body: payload ?? {}),
      };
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
            title: 'Abo',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Abo',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final d = _d;
    const payLabel = {
      'paypal': 'PayPal',
      'credit': 'Guthaben',
      'free': 'Kostenlos',
      'test': 'Testserver',
    };
    final payment = '${d['payment']}';
    final cancelled = d['cancelled'] == true;
    final addons = ((d['addons'] as List?) ?? const []).cast<Map>();
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            titleWidget: Text('${d['name'] ?? 'Abo'}'),
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text(
              '${d['plan'] ?? ''} · ${payLabel[payment] ?? payment}',
              style: TextStyle(color: BrandColors.muted),
            ),
            const SizedBox(height: 12),
            CardBox(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(cancelled ? 'Läuft bis' : 'Bezahlt bis',
                            style: TextStyle(
                                fontSize: 11, color: BrandColors.muted)),
                        Text('${d['paid_until'] ?? '–'}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 18)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            d['yearly'] == true
                                ? 'Pro Jahr'
                                : 'Pro Monat',
                            style: TextStyle(
                                fontSize: 11, color: BrandColors.muted)),
                        Text('${d['price'] ?? ''}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 18)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (payment == 'credit' && !cancelled) ...[
              const SectionTitle('Zahlung mit Guthaben'),
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Automatisch verlängern'),
                      subtitle: Text('Einen Tag vor Ablauf aus dem Guthaben',
                          style: TextStyle(
                              fontSize: 12, color: BrandColors.muted)),
                      value: d['auto_renew'] == true,
                      onChanged: (v) =>
                          _call('settings', 'PUT', payload: {'auto_renew': v}),
                    ),
                    if (d['can_pay_now'] == true)
                      ListTile(
                        leading: const Icon(Icons.credit_card, size: 20),
                        title: Text('Jetzt ${d['price']} zahlen',
                            style: const TextStyle(
                                fontWeight: FontWeight.w600)),
                        onTap: () => _call('pay-now', 'POST'),
                      ),
                  ],
                ),
              ),
            ],
            if (d['can_to_credit'] == true) ...[
              const SectionTitle('Lieber mit Guthaben zahlen'),
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PayPal bucht nichts mehr ab. Deine bezahlte Zeit '
                      'bleibt, danach verlängert sich das Abo aus deinem '
                      'Guthaben.',
                      style: TextStyle(
                          fontSize: 13, color: BrandColors.muted),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () async {
                          final r = await askDialog(
                            context,
                            title: 'Auf Guthaben umstellen?',
                            text: 'PayPal bucht dieses Abo nicht mehr ab. '
                                'Sorg dafür, dass du bis ${d['paid_until']} '
                                'genug Guthaben hast.',
                            fields: [
                              AskField('months', 'Zahlen für',
                                  type: 'select',
                                  value: '1',
                                  options: {
                                    '1': '1 Monat',
                                    if (d['price_year'] != null)
                                      '12':
                                          '12 Monate (−${d['yearly_discount']} %)',
                                  }),
                            ],
                            button: 'Umstellen',
                            submit: (v) => ref.read(apiClientProvider).post(
                                  '/plans/$id/to-credit',
                                  body: {
                                    'months': int.tryParse('${v['months']}')
                                  },
                                ),
                          );
                          if (r != null) _load();
                        },
              label: 'Auf Guthaben umstellen',
            ),
                    ),
                  ],
                ),
              ),
            ],
            if (addons.isNotEmpty) ...[
              const SectionTitle('Extras'),
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final a in addons)
                      ListTile(
                        leading: const Icon(Icons.add, size: 20),
                        title: Text('${a['label']}'),
                        subtitle: Text(
                          '${a['price']} / Monat'
                          '${(a['qty'] as num?)?.toInt() != null && (a['qty'] as num) > 0 ? ' · gebucht: ${a['qty']}×' : ''}',
                          style: TextStyle(
                              fontSize: 12, color: BrandColors.muted),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          final max = (a['max'] as num?)?.toInt() ?? 0;
                          final r = await askDialog(
                            context,
                            title: '${a['label']}',
                            text: 'Der Rest des aktuellen Zeitraums wird '
                                'jetzt vom Guthaben abgezogen.',
                            fields: [
                              AskField('qty', 'Anzahl',
                                  type: 'select',
                                  value: '${a['qty'] ?? 0}',
                                  options: {
                                    for (var i = 0; i <= max; i++)
                                      '$i': '$i×',
                                  }),
                            ],
                            button: 'Übernehmen',
                            submit: (v) => ref.read(apiClientProvider).put(
                                  '/plans/$id/addon',
                                  body: {
                                    'addon_id': a['id'],
                                    'qty': int.tryParse('${v['qty']}'),
                                  },
                                ),
                          );
                          if (r != null) _load();
                        },
                      ),
                  ],
                ),
              ),
            ],
            if (!cancelled && payment != 'test') ...[
              const SectionTitle('Paket'),
              CardBox(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: const Icon(Icons.layers_outlined, size: 20),
                  title: const Text('Paket wechseln',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/billing/change/$id'),
                ),
              ),
            ],
            if (d['can_cancel'] == true) ...[
              const SectionTitle('Kündigen'),
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    if (d['can_freeze'] == true)
                      ListTile(
                        leading:
                            const Icon(Icons.schedule, size: 20),
                        title: const Text('Pause gefällig?'),
                        subtitle: Text(
                            'Einfrieren: nichts wird abgebucht, Dateien bleiben',
                            style: TextStyle(
                                fontSize: 12, color: BrandColors.muted)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          final r = await askDialog(
                            context,
                            title: 'Server einfrieren?',
                            text: 'Der Server wird ausgeschaltet und es '
                                'wird nichts abgebucht. Deine Dateien '
                                'bleiben, die bezahlte Restzeit wird '
                                'gespeichert.',
                            fields: const [
                              AskField('password', 'Dein Passwort',
                                  type: 'password'),
                            ],
                            button: 'Einfrieren',
                            submit: (v) => ref.read(apiClientProvider).post(
                                '/billing/$id/freeze',
                                body: v),
                          );
                          if (r != null) _load();
                        },
                      ),
                    if ((d['offer'] ?? '').toString().isNotEmpty)
                      ListTile(
                        leading: Icon(Icons.star,
                            size: 20, color: BrandColors.success),
                        title: Text(
                            '${d['offer']} Guthaben als Dankeschön',
                            style: const TextStyle(
                                fontWeight: FontWeight.w600)),
                        subtitle: Text(
                            'Bleib bei uns und wir schreiben es dir sofort gut',
                            style: TextStyle(
                                fontSize: 12, color: BrandColors.muted)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _call('offer', 'POST'),
                      ),
                    ListTile(
                      leading: Icon(Icons.close,
                          size: 20, color: BrandColors.error),
                      title: Text('Abo kündigen',
                          style: TextStyle(
                              color: BrandColors.error,
                              fontWeight: FontWeight.w600)),
                      onTap: () async {
                        final reasons = Map<String, String>.from(
                            (d['reasons'] as Map?)
                                    ?.map((k, v) => MapEntry('$k', '$v')) ??
                                const {});
                        final r = await askDialog(
                          context,
                          title: '„${d['name']}“ kündigen?',
                          text: 'Der Server läuft bis ${d['paid_until'] ?? 'zum Ende des Zeitraums'} '
                              'weiter und wird danach abgeschaltet.',
                          danger: true,
                          fields: [
                            AskField('reason_key', 'Warum kündigst du?',
                                type: 'select',
                                value: 'other',
                                options: reasons),
                            const AskField('reason',
                                'Sonst noch etwas? (optional)'),
                            const AskField('password', 'Dein Passwort',
                                type: 'password'),
                          ],
                          button: 'Kündigen',
                          submit: (v) => ref
                              .read(apiClientProvider)
                              .post('/billing/$id/cancel', body: v),
                        );
                        if (r != null && mounted) {
                          context.pop();
                          _load();
                        }
                      },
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
}
