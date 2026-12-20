import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/providers.dart';
import '../../core/utils/external.dart';
import '../../design/shared/ui.dart';
import '../../design/design_scope.dart';
import '../../design/shared/app_colors.dart';
import 'auth_controller.dart';

/// Login-Screen: E-Mail/Benutzername + Passwort, zweite Stufe für den
/// 2FA-Code (HTTP 202), Links zu „Passwort vergessen“/„Konto erstellen“
/// (externe Webseiten wie in der Alt-App).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final auth = ref.read(authProvider.notifier);
    await auth.login(
      email: _email.text,
      password: _password.text,
      code: _code.text,
    );
  }

  void _openWeb(String path) {
    final base = ref.read(apiClientProvider).baseUrl;
    openExternal('${webOriginOf(base)}$path');
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final isIOS = DesignScope.isIOS(context);
    final theme = Theme.of(context);
    final twoFactor = auth.twoFactorPending;

    // Fehler nach dem Verlassen des Screens nicht hängen lassen.
    ref.listen(authProvider.select((s) => s.error), (prev, next) {
      if (next != null && prev == null) {
        showToast(context, next, error: true);
        ref.read(authProvider.notifier).clearError();
      }
    });

    final content = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Image.asset('assets/logo.png', width: 88, height: 88),
            const SizedBox(height: 26),
            Text(
              'Willkommen',
              style: theme.textTheme.headlineLarge?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 36,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Melde dich mit deinem Your-Hoster-Konto an.',
              style: theme.textTheme.bodyLarge
                  ?.copyWith(color: BrandColors.muted),
            ),
            const SizedBox(height: 28),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'E-Mail oder Benutzername',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Pflichtfeld' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _password,
              obscureText: true,
              textInputAction:
                  twoFactor ? TextInputAction.done : TextInputAction.go,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              decoration: const InputDecoration(labelText: 'Passwort'),
              validator: (v) => (v == null || v.isEmpty) ? 'Pflichtfeld' : null,
            ),
            if (twoFactor) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _code,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                onFieldSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText:
                      'Code aus der Authenticator-App (oder Wiederherstellungscode)',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Pflichtfeld' : null,
              ),
            ],
            const SizedBox(height: 20),
            AdaptiveButton.child(
              style: kUseLiquidGlass && PlatformInfo.isIOS26OrHigher()
                  ? AdaptiveButtonStyle.prominentGlass
                  : AdaptiveButtonStyle.filled,
              onPressed: auth.loading ? null : _submit,
              child: auth.loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Anmelden'),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AdaptiveButton(
              style: kUseLiquidGlass && PlatformInfo.isIOS26OrHigher()
                  ? AdaptiveButtonStyle.prominentGlass
                  : AdaptiveButtonStyle.filled,
              onPressed: () => _openWeb('/forgot-password'),
              label: 'Passwort vergessen?',
            ),
                AdaptiveButton(
              style: kUseLiquidGlass && PlatformInfo.isIOS26OrHigher()
                  ? AdaptiveButtonStyle.prominentGlass
                  : AdaptiveButtonStyle.filled,
              onPressed: () => _openWeb('/register'),
              label: 'Konto erstellen',
            ),
              ],
            ),
            if (isIOS) const SizedBox(height: 12),
          ],
        ),
      ),
    );

    return AdaptiveScaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: 24,
              vertical: isIOS ? 24 : 16,
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}
