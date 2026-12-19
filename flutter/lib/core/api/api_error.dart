/// Fehler der API-Schicht – Meldungen exakt wie in der Alt-App.
class ApiError implements Exception {
  ApiError(
    this.message, {
    this.status,
    this.data,
    this.offline = false,
  });

  /// Anzeigetext (deutsch, wie in `www/app.js`).
  final String message;

  /// HTTP-Statuscode, sofern eine Antwort vorlag.
  final int? status;

  /// Vollständiger JSON-Body der Fehlerantwort (sofern vorhanden).
  final Map<String, dynamic>? data;

  /// true, wenn die Netzwerkverbindung fehlgeschlagen ist.
  final bool offline;

  @override
  String toString() => message;
}
