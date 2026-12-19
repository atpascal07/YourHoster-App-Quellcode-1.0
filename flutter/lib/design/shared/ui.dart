import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_error.dart';
import 'app_colors.dart';

/// Server-Status-Labels, exakt wie `STATES` in `www/app.js`.
const Map<String, String> kServerStates = {
  'running': 'Online',
  'starting': 'Startet …',
  'stopping': 'Stoppt …',
  'offline': 'Offline',
  'installing': 'Wird installiert …',
  'suspended': 'Pausiert',
  'unknown': '…',
};

Color serverStateColor(String state) => switch (state) {
      'running' => BrandColors.success,
      'starting' || 'stopping' || 'installing' => BrandColors.info,
      'offline' => BrandColors.error,
      'suspended' => BrandColors.warning,
      _ => BrandColors.muted,
    };

/// Status-Pille mit Punkt + Text (wie `.state` der Alt-App).
class StatePill extends StatelessWidget {
  const StatePill({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  factory StatePill.ofState(String state) => StatePill(
        label: kServerStates[state] ?? state,
        color: serverStateColor(state),
      );

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Navigationszeile mit Icon, Titel, Untertitel und Chevron
/// (Verwaltungslisten der Alt-App).
class NavRow extends StatelessWidget {
  const NavRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.danger = false,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool danger;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color =
        danger ? BrandColors.error : theme.colorScheme.onSurface;
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: color),
      title: Text(
        title,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: BrandColors.muted),
            ),
      trailing: trailing ?? (onTap != null ? const Icon(Icons.chevron_right) : null),
    );
  }
}

/// Karte mit Standardabstand (`.card` der Alt-App).
class CardBox extends StatelessWidget {
  const CardBox({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? BrandColors.card : Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: child,
    );
  }
}

/// Abschnittsüberschrift (`.section`).
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            text,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Leerzustand mit Icon (`.empty`).
class EmptyBox extends StatelessWidget {
  const EmptyBox({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 14),
      child: Column(
        children: [
          Icon(icon, size: 40, color: BrandColors.muted),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: BrandColors.muted),
          ),
        ],
      ),
    );
  }
}

/// Fehleransicht mit „Nochmal versuchen“ (wie `failed()` der Alt-App).
class FailureView extends StatelessWidget {
  const FailureView({super.key, required this.error, required this.retry});

  final Object? error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    final msg = error is ApiError
        ? (error as ApiError).message
        : 'Etwas ist schiefgelaufen.';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(msg, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: retry,
              child: const Text('Nochmal versuchen'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Toast wie `toast()` der Alt-App.
Future<void> showToast(BuildContext context, String msg,
    {bool error = false}) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(msg),
      backgroundColor: error ? BrandColors.error : null,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

/// Bestätigungsdialog (wie `confirmDlg()`).
Future<bool> confirmDlg(
  BuildContext context,
  String msg, {
  String okLabel = 'OK',
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(msg),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(okLabel),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Feld im `askDialog` (wie `fields` der Alt-App).
class AskField {
  const AskField(this.name, this.label,
      {this.type = 'text', this.value = ''});

  final String name;
  final String label;

  /// 'text' | 'password' | 'email' | 'number'
  final String type;
  final String value;
}

/// Formular-Dialog wie `ask()` der Alt-App:
/// liefert die API-Antwort bei Erfolg, null beim Abbrechen.
/// API-Fehler werden im Dialog angezeigt (wie `[data-err]`).
Future<ApiResult?> askDialog(
  BuildContext context, {
  required String title,
  String text = '',
  List<AskField> fields = const [],
  String button = 'OK',
  bool danger = false,
  required Future<ApiResult> Function(Map<String, String> values) submit,
}) {
  return showDialog<ApiResult>(
    context: context,
    builder: (ctx) => _AskDialog(
      title: title,
      text: text,
      fields: fields,
      button: button,
      danger: danger,
      submit: submit,
    ),
  );
}

class _AskDialog extends StatefulWidget {
  const _AskDialog({
    required this.title,
    required this.text,
    required this.fields,
    required this.button,
    required this.danger,
    required this.submit,
  });

  final String title;
  final String text;
  final List<AskField> fields;
  final String button;
  final bool danger;
  final Future<ApiResult> Function(Map<String, String> values) submit;

  @override
  State<_AskDialog> createState() => _AskDialogState();
}

class _AskDialogState extends State<_AskDialog> {
  late final Map<String, TextEditingController> _ctrls;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ctrls = {
      for (final f in widget.fields)
        f.name: TextEditingController(text: f.value),
    };
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final values = {
      for (final e in _ctrls.entries) e.key: e.value.text,
    };
    try {
      final r = await widget.submit(values);
      if (!mounted) return;
      Navigator.of(context).pop(r);
      final msg = r.data['message'];
      if (msg != null && msg.toString().isNotEmpty && context.mounted) {
        await showToast(context, msg.toString());
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.text.isNotEmpty) ...[
                Text(widget.text),
                const SizedBox(height: 12),
              ],
              for (final f in widget.fields) ...[
                TextField(
                  controller: _ctrls[f.name],
                  obscureText: f.type == 'password',
                  keyboardType: f.type == 'email'
                      ? TextInputType.emailAddress
                      : f.type == 'number'
                          ? TextInputType.number
                          : null,
                  decoration: InputDecoration(labelText: f.label),
                ),
                const SizedBox(height: 10),
              ],
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(null),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          style: widget.danger
              ? FilledButton.styleFrom(
                  backgroundColor: BrandColors.error,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: _busy ? null : _submit,
          child: Text(widget.button),
        ),
      ],
    );
  }
}
