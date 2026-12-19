import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_error.dart';
import '../../core/config.dart';
import '../../core/models/user.dart';
import '../../core/providers.dart';
import '../../core/utils/external.dart';
import '../../core/utils/links.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';
import '../auth/auth_controller.dart';

const _appVersion = '1.0.0';

/// Tab „Konto“ – Profil, Mitteilungen, Sicherheit, Links, Abmelden
/// (`GET /me`) wie `accountScreen()` der Alt-App.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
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
      final d = await ref.read(apiClientProvider).get('/me');
      if (!mounted) return;
      setState(() {
        _d = d.data;
        _loading = false;
      });
      final user = d.data['user'];
      if (user is Map) {
        ref
            .read(authProvider.notifier)
            .setUser(User.fromJson(Map<String, dynamic>.from(user)));
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _toggleAlerts() async {
    try {
      final r = await ref.read(apiClientProvider).put('/alerts',
          body: {'server_alerts': _d['server_alerts'] != true});
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'OK').toString());
      _load();
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  Future<void> _logout() async {
    final ok = await confirmDlg(context, 'Abmelden?',
        okLabel: 'Abmelden');
    if (ok) await ref.read(authProvider.notifier).logout();
  }

  void _go(String path) => context.push(path);

  @override
  Widget build(BuildContext context) {
    if (_loading && _d.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _d.isEmpty) {
      return FailureView(error: _error, retry: _load);
    }
    final u = (_d['user'] as Map?) ?? const {};
    final created = (u['created_at'] ?? '').toString();
    String since = '';
    final dt = DateTime.tryParse(created);
    if (dt != null) {
      const months = [
        'Januar', 'Februar', 'März', 'April', 'Mai', 'Juni',
        'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember',
      ];
      since = 'Kunde seit ${months[dt.month - 1]} ${dt.year}';
    }
    final isStaff =
        u['role'] == 'admin' || u['role'] == 'support';
    final unread = (_d['unread'] as num?)?.toInt() ?? 0;
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: '',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text(
              'Konto',
              style: Theme.of(context)
                  .textTheme
                  .headlineLarge
                  ?.copyWith(fontWeight: FontWeight.w800, fontSize: 32),
            ),
            Text('${u['email'] ?? ''}',
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(color: BrandColors.muted)),
            const SizedBox(height: 14),
            CardBox(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundImage: (u['avatar'] ?? '').toString().isNotEmpty
                      ? NetworkImage('${u['avatar']}')
                      : null,
                  child: (u['avatar'] ?? '').toString().isEmpty
                      ? Text(
                          '${u['initials'] ?? (u['name'] ?? '?').toString().substring(0, 2).toUpperCase()}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700),
                        )
                      : null,
                ),
                title: Text('${u['name'] ?? ''}',
                    style:
                        const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(since,
                    style: TextStyle(
                        fontSize: 12, color: BrandColors.muted)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _go('/account/profile'),
              ),
            ),
            if (isStaff) ...[
              const SizedBox(height: 10),
              CardBox(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: const Text('Team-Modus',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('Tickets, Nodes, Server',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _go('/soon/team'),
                ),
              ),
            ],
            const SizedBox(height: 10),
            CardBox(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.notifications_outlined),
                    title: const Text('Mitteilungen'),
                    subtitle: Text(
                        unread > 0 ? '$unread ungelesen' : 'Alles gelesen',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _go('/account/notifications'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.send_outlined),
                    title: const Text('Push-Mitteilungen'),
                    subtitle: Text('In dieser Version nicht verfügbar',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                  ),
                  ListTile(
                    leading:
                        const Icon(Icons.warning_amber_outlined),
                    title: const Text('Server-Warnungen'),
                    subtitle: Text(
                      _d['server_alerts'] == true
                          ? 'An: bei Absturz, vollem Speicher, Backup-Fehler'
                          : 'Aus',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted),
                    ),
                    trailing: AdaptiveSwitch(
                      value: _d['server_alerts'] == true,
                      onChanged: (_) => _toggleAlerts(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            CardBox(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _row(Icons.person_outline, 'Profil',
                      'Name, E-Mail, Bild', '/account/profile'),
                  _row(Icons.receipt_long_outlined,
                      'Rechnungsadresse', 'Steht auf deinen Rechnungen',
                      '/account/address'),
                  _row(Icons.credit_card, 'Guthaben',
                      'Aufladen, Gutscheine, Freunde einladen',
                      '/billing/wallet'),
                  _row(
                    Icons.security_outlined,
                    'Sicherheit',
                    u['two_factor'] == true
                        ? 'Zwei-Faktor aktiv'
                        : 'Zwei-Faktor ist aus',
                    '/account/security',
                  ),
                  _row(Icons.code, 'API-Zugänge & Geräte',
                      'Wer auf dein Konto zugreift', '/account/tokens'),
                ],
              ),
            ),
            const SizedBox(height: 10),
            CardBox(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _row(Icons.description_outlined, 'Hilfe-Center',
                      'Anleitungen und häufige Fragen', '/support/help'),
                  _row(Icons.newspaper_outlined, 'Neuigkeiten',
                      'Was sich zuletzt geändert hat',
                      '/account/changelog'),
                  _row(Icons.star_outline, 'Ideen & Wünsche',
                      'Funktionen vorschlagen und voten',
                      '/account/ideas'),
                  _webRow(Icons.language, 'Serverliste',
                      'Server unserer Kunden', '/server-liste'),
                  _webRow(Icons.description_outlined, 'AGB', null,
                      '/legal/terms'),
                  _webRow(Icons.lock_outline, 'Datenschutz', null,
                      '/legal/privacy'),
                  _webRow(Icons.info_outline, 'Impressum', null,
                      '/legal/imprint'),
                ],
              ),
            ),
            const SizedBox(height: 10),
            CardBox(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.logout,
                    color: BrandColors.error),
                title: Text('Abmelden',
                    style: TextStyle(
                        color: BrandColors.error,
                        fontWeight: FontWeight.w600)),
                onTap: _logout,
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: Text('Your Hoster App $_appVersion',
                  style:
                      TextStyle(fontSize: 12, color: BrandColors.muted)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(IconData icon, String title, String? sub, String path) {
    return ListTile(
      leading: Icon(icon, size: 20),
      title: Text(title,
          style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: sub == null
          ? null
          : Text(sub,
              style:
                  TextStyle(fontSize: 12, color: BrandColors.muted)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _go(path),
    );
  }

  Widget _webRow(IconData icon, String title, String? sub, String path) {
    final base = ref.read(apiClientProvider).baseUrl;
    return ListTile(
      leading: Icon(icon, size: 20),
      title: Text(title,
          style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: sub == null
          ? null
          : Text(sub,
              style:
                  TextStyle(fontSize: 12, color: BrandColors.muted)),
      trailing: const Icon(Icons.open_in_new, size: 18),
      onTap: () => openExternal('${webOriginOf(base)}$path'),
    );
  }
}

// ---------------------------------------------------------------------------
// Profil – `GET/PUT /account`, Avatar (Multipart), Verify, Delete
// ---------------------------------------------------------------------------
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  Map<String, dynamic> _d = const {};
  bool _loading = true;
  bool _saving = false;
  Object? _error;
  late final TextEditingController _name;
  late final TextEditingController _email;
  bool _changelogMails = false;
  bool _newsletter = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
    _email = TextEditingController();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(apiClientProvider).get('/account');
      if (!mounted) return;
      setState(() {
        _d = d.data;
        _name.text = '${d.data['name'] ?? ''}';
        _email.text = '${d.data['email'] ?? ''}';
        _changelogMails = d.data['changelog_mails'] == true;
        _newsletter = d.data['newsletter'] == true;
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
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'email': _email.text.trim(),
      'changelog_mails': _changelogMails,
      'newsletter': _newsletter,
    };
    setState(() => _saving = true);
    try {
      final api = ref.read(apiClientProvider);
      if (_email.text.trim().toLowerCase() !=
          '${_d['email'] ?? ''}'.toLowerCase()) {
        final r = await askDialog(
          context,
          title: 'E-Mail ändern',
          text: 'Bestätige mit deinem Passwort. Danach schicken wir dir '
              'einen Bestätigungslink.',
          fields: const [
            AskField('current_password', 'Passwort', type: 'password'),
          ],
          button: 'Ändern',
          submit: (v) => api.put('/account',
              body: {...body, 'current_password': v['current_password']}),
        );
        if (r != null) _load();
      } else {
        final r = await api.put('/account', body: body);
        final msg = r.data['message'];
        if (mounted) await showToast(context, (msg ?? 'OK').toString());
        _load();
      }
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _uploadAvatar() async {
    // Avatar-Auswahl: plattformübergreifend über den Datei-Dialog.
    // (Entspricht <input type=file> der Alt-App.)
    try {
      // ignore: depend_on_referenced_packages
      final input = await _pickImageBytes();
      if (input == null) return;
      final form = FormData.fromMap({
        'avatar': MultipartFile.fromBytes(input,
            filename: 'avatar.png'),
      });
      final r = await ref.read(apiClientProvider)
          .sendForm('/account/avatar', form);
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'OK').toString());
      _load();
    } catch (e) {
      if (mounted) await showToast(context, '$e', error: true);
    }
  }

  Future<List<int>?> _pickImageBytes() async {
    // Datei-Auswahl ohne zusätzliche Plugin-Abhängigkeit:
    // file_picker wird in Phase 7 (QA) ergänzt; bis dahin Hinweis.
    if (mounted) {
      await showToast(context,
          'Bildauswahl folgt mit der nächsten Aktualisierung.');
    }
    return null;
  }

  Future<void> _removeAvatar() async {
    try {
      final r = await ref.read(apiClientProvider).post(
          '/account/avatar',
          body: {'remove': true});
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'OK').toString());
      _load();
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  Future<void> _verify() async {
    try {
      final r = await ref
          .read(apiClientProvider)
          .post('/account/verify', body: <String, dynamic>{});
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'OK').toString());
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  Future<void> _delete() async {
    final r = await askDialog(
      context,
      title: 'Konto endgültig löschen?',
      text: 'Dein Konto und alle Daten werden gelöscht. Rechnungen '
          'bleiben für die Buchhaltung. Tippe zur Bestätigung deinen '
          'Benutzernamen „${_d['name'] ?? ''}“.',
      danger: true,
      fields: const [
        AskField('confirm', 'Benutzername'),
        AskField('current_password', 'Passwort', type: 'password'),
      ],
      button: 'Konto löschen',
      submit: (v) => ref
          .read(apiClientProvider)
          .post('/account/delete', body: v),
    );
    if (r != null) {
      final msg = r.data['message'];
      await ref.read(authProvider.notifier).logout();
      if (mounted) await showToast(context, (msg ?? 'Konto gelöscht').toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Profil',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Profil',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final verified = _d['verified'] == true;
    final avatar = '${_d['avatar'] ?? ''}';
    final localAvatar = avatar.isNotEmpty && !avatar.startsWith('http');
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Profil',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text(verified ? 'E-Mail bestätigt' : 'E-Mail noch nicht bestätigt',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            CardBox(
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundImage: avatar.startsWith('http')
                        ? NetworkImage(avatar)
                        : null,
                    child: avatar.isEmpty
                        ? Text(
                            (_d['name'] ?? '?')
                                .toString()
                                .substring(0, 2)
                                .toUpperCase(),
                            style: const TextStyle(fontSize: 22))
                        : null,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _uploadAvatar,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.add, size: 18), const SizedBox(width: 6), const Text('Bild wählen')]),
            ),
                        if (localAvatar) ...[
                          const SizedBox(height: 8),
                          AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _removeAvatar,
              label: 'Bild entfernen',
              textColor: BrandColors.error,
            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (!verified) ...[
              const SizedBox(height: 12),
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.mail_outline,
                            color: BrandColors.warning),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                              'Bitte bestätige deine E-Mail-Adresse'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('Ohne Bestätigung kannst du nichts bestellen.',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    const SizedBox(height: 10),
                    AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _verify,
              label: 'Link nochmal senden',
            ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _name,
                    maxLength: 32,
                    autocorrect: false,
                    decoration: const InputDecoration(
                        counterText: '',
                        labelText: 'Benutzername'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration:
                        const InputDecoration(labelText: 'E-Mail'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Neuigkeiten per E-Mail'),
                    subtitle: Text('Wenn es neue Funktionen gibt',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    value: _changelogMails,
                    onChanged: (v) =>
                        setState(() => _changelogMails = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Newsletter'),
                    subtitle: Text(
                        'Angebote und News, höchstens ein paar Mal im Jahr',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    value: _newsletter,
                    onChanged: (v) => setState(() => _newsletter = v),
                  ),
                  const SizedBox(height: 8),
                  AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Speichert …' : 'Speichern'),
            ),
                ],
              ),
            ),
            if ((_d['discord'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 12),
              CardBox(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: const Icon(Icons.forum_outlined, size: 20),
                  title: const Text('Discord verknüpft'),
                  subtitle: Text('${_d['discord']}',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted)),
                ),
              ),
            ],
            if (_d['can_delete'] == true) ...[
              const SizedBox(height: 12),
              CardBox(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(Icons.delete_outline,
                      color: BrandColors.error),
                  title: Text('Konto löschen',
                      style: TextStyle(
                          color: BrandColors.error,
                          fontWeight: FontWeight.w600)),
                  subtitle: Text(
                      'Geht erst, wenn alle Abos beendet sind',
                      style: TextStyle(
                          fontSize: 12, color: BrandColors.muted)),
                  onTap: _delete,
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
// Rechnungsadresse – `GET /account`, `PUT /account/billing`
// ---------------------------------------------------------------------------
class AddressScreen extends ConsumerStatefulWidget {
  const AddressScreen({super.key});

  @override
  ConsumerState<AddressScreen> createState() => _AddressScreenState();
}

class _AddressScreenState extends ConsumerState<AddressScreen> {
  Map<String, dynamic> _d = const {};
  bool _loading = true;
  bool _saving = false;
  Object? _error;
  final Map<String, TextEditingController> _c = {};

  @override
  void initState() {
    super.initState();
    for (final k in [
      'billing_name', 'billing_company', 'billing_street',
      'billing_zip', 'billing_city', 'vat_id',
    ]) {
      _c[k] = TextEditingController();
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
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
      final d = await ref.read(apiClientProvider).get('/account');
      if (!mounted) return;
      final b = (d.data['billing'] as Map?) ?? const {};
      setState(() {
        _d = d.data;
        for (final k in _c.keys) {
          _c[k]!.text = '${b[k] ?? ''}';
        }
        _country = '${b['billing_country'] ?? ''}';
        _loading = false;
      });
      if (_country.isEmpty) {
        final countries = _d['countries'];
        if (countries is Map && countries.isNotEmpty) {
          _country = '${countries.keys.first}';
        }
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  String _country = '';

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final body = <String, dynamic>{
        for (final e in _c.entries)
          e.key: e.value.text.trim().isEmpty ? null : e.value.text.trim(),
        'billing_country': _country.isEmpty ? null : _country,
      };
      final r = await ref
          .read(apiClientProvider)
          .put('/account/billing', body: body);
      final msg = r.data['message'];
      if (mounted) await showToast(context, (msg ?? 'OK').toString());
      if (mounted) context.pop();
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
            title: 'Rechnungsadresse',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Rechnungsadresse',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final countries = (_d['countries'] as Map?) ?? const {};
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Rechnungsadresse',
          ),
      body: ListView(
        padding: glassListPadding(context, top: 8, bottom: 24, hasTabBar: true),
        children: [
          Text('Steht auf deinen Rechnungen.',
              style: TextStyle(color: BrandColors.muted)),
          const SizedBox(height: 12),
          CardBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                    controller: _c['billing_name'],
                    decoration:
                        const InputDecoration(labelText: 'Name')),
                const SizedBox(height: 10),
                TextField(
                    controller: _c['billing_company'],
                    decoration: const InputDecoration(
                        labelText: 'Firma (optional)')),
                const SizedBox(height: 10),
                TextField(
                    controller: _c['billing_street'],
                    decoration: const InputDecoration(
                        labelText: 'Straße und Hausnummer')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                          controller: _c['billing_zip'],
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'PLZ')),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                          controller: _c['billing_city'],
                          decoration:
                              const InputDecoration(labelText: 'Ort')),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _country.isEmpty ? null : _country,
                  decoration: const InputDecoration(labelText: 'Land'),
                  items: [
                    for (final e in countries.entries)
                      DropdownMenuItem(
                          value: '${e.key}', child: Text('${e.value}')),
                  ],
                  onChanged: (v) => setState(() => _country = v ?? ''),
                ),
                const SizedBox(height: 10),
                TextField(
                    controller: _c['vat_id'],
                    autocorrect: false,
                    decoration: const InputDecoration(
                        labelText:
                            'UID-Nummer (optional, z. B. ATU12345678)')),
                const SizedBox(height: 16),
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
    );
  }
}

// ---------------------------------------------------------------------------
// Sicherheit – `GET /security`, Passwort, 2FA, Passkeys, Events
// ---------------------------------------------------------------------------
class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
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
      final d = await ref.read(apiClientProvider).get('/security');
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

  Future<void> _password() async {
    await askDialog(
      context,
      title: 'Passwort ändern',
      text: 'Mindestens 10 Zeichen mit Buchstaben und Zahlen. Andere '
          'Geräte werden danach abgemeldet.',
      fields: const [
        AskField('current_password', 'Aktuelles Passwort',
            type: 'password'),
        AskField('password', 'Neues Passwort', type: 'password'),
        AskField('password_confirmation', 'Neues Passwort wiederholen',
            type: 'password'),
      ],
      button: 'Speichern',
      submit: (v) => ref
          .read(apiClientProvider)
          .put('/security/password', body: v),
    );
  }

  Future<void> _logoutOthers() async {
    final r = await askDialog(
      context,
      title: 'Andere Geräte abmelden?',
      text: 'Alle Browser und anderen App-Geräte müssen sich neu '
          'anmelden. Dieses Gerät bleibt angemeldet.',
      fields: const [],
      button: 'Abmelden',
      submit: (v) => ref.read(apiClientProvider).post(
          '/security/logout-others',
          body: <String, dynamic>{}),
    );
    if (r != null) _load();
  }

  void _showCodes(List codes) {
    showActionsSheet(
      context,
      title: 'Wiederherstellungscodes',
      subtitle: 'Einmalig notieren – so funktioniert der Login ohne '
          'Authenticator-App:\n${codes.join('  ')}',
      actions: [
        SheetAction(
          icon: Icons.copy,
          label: 'Alle kopieren',
          onTap: () async {
            // ignore: use_build_context_synchronously
            await Clipboard.setData(
                ClipboardData(text: codes.join('\n')));
          },
        ),
      ],
    );
  }

  Future<void> _twoFactorOn() async {
    final r = await askDialog(
      context,
      title: 'Zwei-Faktor einschalten',
      text: 'Bestätige zuerst mit deinem Passwort.',
      fields: const [
        AskField('current_password', 'Passwort', type: 'password'),
      ],
      button: 'Weiter',
      submit: (v) => ref.read(apiClientProvider)
          .post('/security/two-factor', body: v),
    );
    if (r == null) return;
    final uri = '${r.data['uri'] ?? ''}';
    final secret = '${r.data['secret'] ?? ''}';
    if (!mounted) return;
    final codeCtrl = TextEditingController();
    final code = await showDialog<ApiResult>(
      context: context,
      builder: (ctx) {
        String? err;
        var busy = false;
        return StatefulBuilder(
          builder: (ctx, setSt) => AlertDialog(
            title: const Text('Mit der Authenticator-App verbinden'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Scanne den Code (z. B. Google Authenticator, '
                    'Microsoft Authenticator oder 2FAS) oder gib den '
                    'Schlüssel ein.',
                    style: const TextStyle(fontSize: 14),
                  ),
                  if (uri.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.all(8),
                      child: QrImageView(data: uri, size: 170),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SelectableText(
                    secret.replaceAllMapped(
                        RegExp(r'.{4}'), (m) => '${m[0]} '),
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                  if (uri.isNotEmpty)
                    AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: () => openExternal(uri),
              label: 'In Authenticator-App öffnen',
            ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: codeCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 8,
                    decoration: const InputDecoration(
                      counterText: '',
                      labelText: '6-stelliger Code aus der App',
                    ),
                  ),
                  if (err != null)
                    Text(err!,
                        style: TextStyle(
                            color: Theme.of(ctx).colorScheme.error)),
                ],
              ),
            ),
            actions: [
              AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: busy ? null : () => Navigator.of(ctx).pop(),
              label: 'Abbrechen',
            ),
              AdaptiveButton(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: busy
                    ? null
                    : () async {
                        setSt(() {
                          busy = true;
                          err = null;
                        });
                        try {
                          final x = await ref
                              .read(apiClientProvider)
                              .post('/security/two-factor/confirm',
                                  body: {'code': codeCtrl.text});
                          if (ctx.mounted) Navigator.of(ctx).pop(x);
                        } on ApiError catch (e) {
                          setSt(() {
                            busy = false;
                            err = e.message;
                          });
                        }
                      },
              label: 'Einschalten',
            ),
            ],
          ),
        );
      },
    );
    codeCtrl.dispose();
    if (code != null) {
      final codes = code.data['recovery_codes'];
      if (codes is List && mounted) _showCodes(codes);
      _load();
    }
  }

  Future<void> _twoFactorOff() async {
    final r = await askDialog(
      context,
      title: 'Zwei-Faktor ausschalten?',
      text: 'Dein Konto ist dann nur noch mit dem Passwort geschützt.',
      danger: true,
      fields: const [
        AskField('current_password', 'Passwort', type: 'password'),
      ],
      button: 'Ausschalten',
      submit: (v) => ref.read(apiClientProvider).post(
          '/security/two-factor/disable',
          body: v),
    );
    if (r != null) _load();
  }

  Future<void> _newCodes() async {
    final r = await askDialog(
      context,
      title: 'Neue Wiederherstellungscodes',
      text: 'Die alten Codes funktionieren danach nicht mehr.',
      fields: const [
        AskField('current_password', 'Passwort', type: 'password'),
      ],
      button: 'Erstellen',
      submit: (v) => ref.read(apiClientProvider).post(
          '/security/recovery-codes',
          body: v),
    );
    if (r != null) {
      final codes = r.data['recovery_codes'];
      if (codes is List) _showCodes(codes);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Sicherheit',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Sicherheit',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    final twoFactor = _d['two_factor'] == true;
    final passkeys = ((_d['passkeys'] as List?) ?? const []).cast<Map>();
    final events = ((_d['events'] as List?) ?? const []).cast<Map>();
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Sicherheit',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Anmeldung und Geräte',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 12),
            CardBox(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.key_outlined, size: 20),
                    title: const Text('Passwort ändern',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('Gilt auch fürs Game-Panel',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _password,
                  ),
                  if (twoFactor) ...[
                    ListTile(
                      leading:
                          const Icon(Icons.password_outlined, size: 20),
                      title: const Text(
                          'Neue Wiederherstellungscodes',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                          '${_d['recovery_left'] ?? 0} übrig',
                          style: TextStyle(
                              fontSize: 12, color: BrandColors.muted)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _newCodes,
                    ),
                    ListTile(
                      leading: Icon(Icons.shield_outlined,
                          size: 20, color: BrandColors.error),
                      title: Text('Zwei-Faktor ausschalten',
                          style: TextStyle(
                              color: BrandColors.error,
                              fontWeight: FontWeight.w600)),
                      onTap: _twoFactorOff,
                    ),
                  ] else
                    ListTile(
                      leading: Icon(Icons.shield_outlined,
                          size: 20, color: BrandColors.success),
                      title: const Text('Zwei-Faktor einschalten',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('Mit einer Authenticator-App',
                          style: TextStyle(
                              fontSize: 12, color: BrandColors.muted)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _twoFactorOn,
                    ),
                  ListTile(
                    leading: const Icon(Icons.logout, size: 20),
                    title: const Text(
                        'Alle anderen Geräte abmelden',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('Browser und andere Handys',
                        style: TextStyle(
                            fontSize: 12, color: BrandColors.muted)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _logoutOthers,
                  ),
                ],
              ),
            ),
            if (passkeys.isNotEmpty) ...[
              const SectionTitle('Passkeys'),
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final p in passkeys)
                      ListTile(
                        leading:
                            const Icon(Icons.key_outlined, size: 20),
                        title: Text('${p['name']}'),
                        subtitle: Text(
                          'seit ${p['created']}'
                          '${(p['last_used'] ?? '').toString().isNotEmpty ? ' · zuletzt ${p['last_used']}' : ''}',
                          style: TextStyle(
                              fontSize: 12, color: BrandColors.muted),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          showActionsSheet(
                            context,
                            title: '${p['name']}',
                            subtitle: 'Passkey seit ${p['created']}',
                            actions: [
                              SheetAction(
                                icon: Icons.edit_outlined,
                                label: 'Umbenennen',
                                onTap: () async {
                                  final r = await askDialog(
                                    context,
                                    title: 'Passkey umbenennen',
                                    fields: [
                                      AskField('name', 'Name',
                                          value: '${p['name']}'),
                                    ],
                                    button: 'Speichern',
                                    submit: (v) => ref
                                        .read(apiClientProvider)
                                        .patch(
                                            '/security/passkeys/${p['id']}',
                                            body: v),
                                  );
                                  if (r != null) _load();
                                },
                              ),
                              SheetAction(
                                icon: Icons.delete_outline,
                                label: 'Entfernen',
                                danger: true,
                                onTap: () async {
                                  final r = await askDialog(
                                    context,
                                    title: 'Passkey entfernen?',
                                    danger: true,
                                    fields: const [
                                      AskField('current_password',
                                          'Passwort',
                                          type: 'password'),
                                    ],
                                    button: 'Entfernen',
                                    submit: (v) => ref
                                        .read(apiClientProvider)
                                        .post(
                                            '/security/passkeys/${p['id']}/delete',
                                            body: v),
                                  );
                                  if (r != null) _load();
                                },
                              ),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 14),
                child: Text(
                    'Neue Passkeys legst du im Browser an.',
                    style: TextStyle(
                        fontSize: 12, color: BrandColors.muted)),
              ),
            ],
            const SectionTitle('Letzte Anmeldungen'),
            CardBox(
              padding: EdgeInsets.zero,
              child: events.isEmpty
                  ? ListTile(
                      title: Text('Noch keine.',
                          style:
                              TextStyle(color: BrandColors.muted)),
                    )
                  : Column(
                      children: [
                        for (final e in events)
                          ListTile(
                            leading: Icon(
                              e['ok'] == true
                                  ? Icons.check_circle_outline
                                  : Icons.cancel_outlined,
                              size: 20,
                              color: e['ok'] == true
                                  ? BrandColors.success
                                  : BrandColors.error,
                            ),
                            title: Text('${e['device']}'),
                            subtitle: Text(
                              [
                                '${e['date']}',
                                '${e['ip'] ?? ''}',
                                if (e['ok'] != true) 'fehlgeschlagen',
                              ].where((s) => s.isNotEmpty).join(' · '),
                              style: TextStyle(
                                  fontSize: 12,
                                  color: BrandColors.muted),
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
}

// ---------------------------------------------------------------------------
// API-Zugänge & Geräte – `GET/POST/DELETE /tokens`
// ---------------------------------------------------------------------------
class TokensScreen extends ConsumerStatefulWidget {
  const TokensScreen({super.key});

  @override
  ConsumerState<TokensScreen> createState() => _TokensScreenState();
}

class _TokensScreenState extends ConsumerState<TokensScreen> {
  List<dynamic> _tokens = const [];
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
      final d = await ref.read(apiClientProvider).get('/tokens');
      if (!mounted) return;
      setState(() {
        _tokens = (d.data['tokens'] as List?) ?? const [];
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
      title: 'API-Token erstellen',
      fields: const [
        AskField('name', 'Name, z. B. „Discord-Bot“'),
        AskField('abilities', 'Darf zusätzlich zum Lesen',
            type: 'checks',
            options: {
              'power': 'Server starten, stoppen, neu starten',
              'backups': 'Backups erstellen',
            }),
        AskField('expires', 'Gültig',
            type: 'select',
            value: '90',
            options: {
              '30': '30 Tage',
              '90': '90 Tage',
              '365': '1 Jahr',
              'never': 'Unbegrenzt',
            }),
        AskField('current_password', 'Dein Passwort', type: 'password'),
      ],
      button: 'Erstellen',
      submit: (v) => ref
          .read(apiClientProvider)
          .post('/tokens', body: v),
    );
    if (r == null) return;
    final token = '${r.data['token'] ?? ''}';
    if (token.isNotEmpty && mounted) {
      await showActionsSheet(
        context,
        title: 'Dein neuer Token',
        subtitle: 'Kopier ihn jetzt, er wird nicht noch einmal '
            'angezeigt.\n$token',
        actions: [
          SheetAction(
            icon: Icons.copy,
            label: 'Kopieren',
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: token));
            },
          ),
        ],
      );
    }
    _load();
  }

  Future<void> _remove(Map t) async {
    if (t['current'] == true) {
      await showToast(context,
          'Das ist dieses Gerät. Zum Abmelden: Konto → Abmelden.');
      return;
    }
    final r = await askDialog(
      context,
      title: '„${t['name']}“ entfernen?',
      text: t['app'] == true
          ? 'Das Gerät wird abgemeldet.'
          : 'Skripte mit diesem Token funktionieren sofort nicht mehr.',
      danger: true,
      fields: const [],
      button: 'Entfernen',
      submit: (v) => ref
          .read(apiClientProvider)
          .delete('/tokens/${t['id']}'),
    );
    if (r != null) _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'API & Geräte',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'API & Geräte',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    const abil = {
      'read': 'lesen',
      'power': 'starten/stoppen',
      'backups': 'Backups',
      'app': 'App',
    };
    final base =
        ref.read(apiClientProvider).baseUrl.replaceFirst('/app', '');
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'API & Geräte',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Apps und Skripte mit Zugriff auf dein Konto',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 14),
            AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _create,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.add, size: 18), const SizedBox(width: 6), const Text('API-Token erstellen')]),
            ),
            const SizedBox(height: 14),
            if (_tokens.isEmpty)
              const EmptyBox(
                  icon: Icons.code, text: 'Keine Zugänge.')
            else
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final raw in _tokens)
                      Builder(builder: (context) {
                        final t = raw as Map;
                        final abilities =
                            ((t['abilities'] as List?) ?? const [])
                                .map((a) => abil['$a'] ?? '$a')
                                .join(', ');
                        return ListTile(
                          leading: Icon(
                              t['app'] == true
                                  ? Icons.dns_outlined
                                  : Icons.code,
                              size: 20),
                          title: Text(
                              '${t['name']}${t['current'] == true ? ' · dieses Gerät' : ''}'),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '…${t['hint'] ?? ''} · $abilities',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: BrandColors.muted),
                              ),
                              Text(
                                [
                                  t['last_used'] != null
                                      ? 'zuletzt ${t['last_used']}'
                                      : 'noch nie benutzt',
                                  if ((t['expires'] ?? '')
                                      .toString()
                                      .isNotEmpty)
                                    'läuft ab ${t['expires']}',
                                ].join(' · '),
                                style: TextStyle(
                                    fontSize: 12,
                                    color: BrandColors.muted),
                              ),
                            ],
                          ),
                          trailing: t['current'] == true
                              ? null
                              : Icon(Icons.cancel_outlined,
                                  color: BrandColors.error, size: 20),
                          onTap: () => _remove(t),
                        );
                      }),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'Mit API-Tokens steuerst du deine Server aus eigenen '
                'Skripten: $base/api/v1',
                style: TextStyle(fontSize: 12, color: BrandColors.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Ideen & Wünsche – `GET/POST /ideas`, `POST /ideas/{id}/vote`
// ---------------------------------------------------------------------------
class IdeasScreen extends ConsumerStatefulWidget {
  const IdeasScreen({super.key});

  @override
  ConsumerState<IdeasScreen> createState() => _IdeasScreenState();
}

class _IdeasScreenState extends ConsumerState<IdeasScreen> {
  List<dynamic> _items = const [];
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
      final d = await ref.read(apiClientProvider).get('/ideas');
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

  Color _tone(String status) => switch (status) {
        'planned' => BrandColors.info,
        'doing' => BrandColors.warning,
        'done' => BrandColors.success,
        'declined' => BrandColors.error,
        _ => BrandColors.muted,
      };

  Future<void> _vote(Map x) async {
    HapticFeedback.lightImpact();
    try {
      final r = await ref.read(apiClientProvider)
          .post('/ideas/${x['id']}/vote', body: <String, dynamic>{});
      if (!mounted) return;
      setState(() {
        x['voted'] = r.data['voted'];
        x['votes'] = r.data['votes'];
      });
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  Future<void> _create() async {
    final r = await askDialog(
      context,
      title: 'Neue Idee',
      text: 'Andere können dafür stimmen. Wir sagen dir Bescheid, wenn '
          'es geplant oder fertig ist.',
      fields: const [
        AskField('title', 'Was wünschst du dir?'),
        AskField('body', 'Details (optional)'),
      ],
      button: 'Vorschlagen',
      submit: (v) => ref.read(apiClientProvider).post('/ideas', body: {
            'title': v['title'],
            'body':
                ((v['body'] ?? '') as String).isEmpty ? null : v['body'],
          }),
    );
    if (r != null) _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Ideen & Wünsche',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Ideen & Wünsche',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Ideen & Wünsche',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            Text('Was sollen wir als Nächstes bauen?',
                style: TextStyle(color: BrandColors.muted)),
            const SizedBox(height: 14),
            AdaptiveButton.child(
              style: PlatformInfo.isIOS26OrHigher() ? AdaptiveButtonStyle.prominentGlass : AdaptiveButtonStyle.filled,
              onPressed: _create,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.add, size: 18), const SizedBox(width: 6), const Text('Idee vorschlagen')]),
            ),
            const SizedBox(height: 14),
            if (_items.isEmpty)
              const EmptyBox(
                  icon: Icons.star_outline,
                  text: 'Noch keine Ideen. Sei der oder die Erste!')
            else
              for (final raw in _items)
                Builder(builder: (context) {
                  final x = raw as Map;
                  final voted = x['voted'] == true;
                  final closed = x['closed'] == true;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: CardBox(
                      child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          children: [
                            IconButton(
                              onPressed:
                                  closed ? null : () => _vote(x),
                              icon: Icon(
                                Icons.keyboard_arrow_up,
                                color: voted
                                    ? BrandColors.accent
                                    : BrandColors.muted,
                                size: 30,
                              ),
                            ),
                            Text('${x['votes']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                          ],
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${x['title']}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text('${x['status_label']}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _tone('${x['status']}'))),
                              if ((x['body'] ?? '')
                                  .toString()
                                  .isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text('${x['body']}',
                                    style: const TextStyle(fontSize: 13)),
                              ],
                              if ((x['team_note'] ?? '')
                                  .toString()
                                  .isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text('Team: ${x['team_note']}',
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: BrandColors.accentText)),
                              ],
                            ],
                          ),
                        ),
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

// ---------------------------------------------------------------------------
// Mitteilungen – `GET /notifications`, `POST /notifications/read`
// ---------------------------------------------------------------------------
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  List<dynamic> _items = const [];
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
      final d = await api.get('/notifications');
      if (!mounted) return;
      setState(() {
        _items = (d.data['notifications'] as List?) ?? const [];
        _loading = false;
      });
      if (_items.any((n) => n['read'] != true)) {
        api
            .post('/notifications/read', body: <String, dynamic>{})
            .catchError((Object _) => const ApiResult(200, {}));
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _open(Map n) {
    final url = '${n['url'] ?? ''}';
    if (url.isEmpty) return;
    // Panel-Links öffnen die passende App-Seite (openLink, app.js:1740).
    openPanelLink(context, ref, url);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Mitteilungen',
          ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AdaptiveScaffold(
        appBar: AdaptiveAppBar(
            title: 'Mitteilungen',
          ),
        body: FailureView(error: _error, retry: _load),
      );
    }
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Mitteilungen',
          ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: glassListPadding(context, top: 0, bottom: 24, hasTabBar: true),
          children: [
            if (_items.isEmpty)
              const EmptyBox(
                  icon: Icons.notifications_none, text: 'Keine Mitteilungen.')
            else
              CardBox(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final raw in _items)
                      Builder(builder: (context) {
                        final n = raw as Map;
                        final read = n['read'] == true;
                        return ListTile(
                          leading: Icon(
                            Icons.notifications_none,
                            color: read ? BrandColors.muted : BrandColors.accent,
                          ),
                          title: Text(
                            '${n['title']}',
                            style: TextStyle(
                              fontWeight:
                                  read ? FontWeight.w400 : FontWeight.w600,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${n['body']}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: BrandColors.muted)),
                              Text('${n['date']}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: BrandColors.muted)),
                            ],
                          ),
                          onTap: () => _open(n),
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
