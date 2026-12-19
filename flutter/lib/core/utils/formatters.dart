/// Formatierer – identische Logik wie die Helfer in `www/app.js`.
library;

/// Bytes formatieren (`bytes()` der Alt-App).
String formatBytes(num b) {
  final n = b.toDouble();
  if (n < 1024 * 1024) return '${(n / 1024).round()} KB';
  if (n < 1024 * 1024 * 1024) {
    return '${(n / (1024 * 1024)).round()} MB';
  }
  final g = (n / (1024 * 1024 * 1024)).toStringAsFixed(1);
  return '${g.replaceFirst('.', ',')} GB';
}

/// Uptime formatieren (`uptime()` der Alt-App).
String formatUptime(num seconds) {
  final s = seconds.round();
  final d = s ~/ 86400;
  final h = (s % 86400) ~/ 3600;
  final m = (s % 3600) ~/ 60;
  if (d > 0) return '$d T $h Std';
  if (h > 0) return '$h Std $m Min';
  return '$m Min';
}

/// Datum wie `fmtDate()` der Alt-App (`de-AT`, medium/short):
/// `18.12.2026, 14:30`.
String fmtDate(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return '';
  String p2(int n) => n.toString().padLeft(2, '0');
  return '${p2(dt.day)}.${p2(dt.month)}.${dt.year}, ${p2(dt.hour)}:${p2(dt.minute)}';
}
