import 'package:url_launcher/url_launcher.dart';

/// Öffnet eine URL im Browser.
///
/// Die Alt-App nutzt Capacitor `Browser.open` (In-App-Browser) mit Fallback
/// auf `window.open` – hier `LaunchMode.inAppBrowserView` (gleiche
/// Präsentation) mit Fallback auf externen Browser.
Future<void> openExternal(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    if (!ok) await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }
}
