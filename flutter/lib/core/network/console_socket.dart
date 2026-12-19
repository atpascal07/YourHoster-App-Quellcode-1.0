import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../api/api_client.dart';
import '../api/api_error.dart';

/// Live-Konsole über das WebSocket-Protokoll des Panels.
///
/// Protokoll exakt wie `consoleScreen()` in `www/app.js`:
/// 1. `GET /servers/{id}/console` → `{socket, token}`
/// 2. Verbinden, dann `{event: 'auth', args: [token]}` senden
/// 3. `auth success` → Ausgabe leeren, `{event: 'send logs', args: [null]}`
/// 4. Events: `console output` / `install output`, `status` (State-Key),
///    `daemon message`, `token expiring|expired` → neuen Token holen.
/// 5. Schließen: max. 3 Wiederverbindungsversuche, Backoff 2000×tries ms.
class ConsoleSocket {
  ConsoleSocket({
    required this.api,
    required this.serverId,
    this.onOutput,
    this.onStatusKey,
    this.onDaemonMessage,
    this.onStatusText,
    this.onConnected,
  });

  final ApiClient api;
  final String serverId;

  /// Konsolazeile (ANSI-Bereinigung passiert im Screen).
  final void Function(String line)? onOutput;

  /// Status-Event mit State-Key (z. B. `running`) – UI mappt auf Labels.
  final void Function(String stateKey)? onStatusKey;

  /// Daemon-Meldung (roher Text).
  final void Function(String message)? onDaemonMessage;

  /// Verbindungstexte wie in der Alt-App:
  /// 'Verbinde …' / 'Live verbunden' / 'Verbinde neu …' /
  /// 'Verbindung verloren. Zurück und nochmal öffnen.' / API-Fehler.
  final void Function(String text)? onStatusText;

  /// Nach `auth success` (Ausgabe leeren).
  final void Function()? onConnected;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _retry;
  int _tries = 0;
  bool _closed = false;

  bool get isOpen => _channel != null && !_closed;

  Future<void> connect() async {
    if (_closed) return;
    onStatusText?.call(_tries == 0 ? 'Verbinde …' : 'Verbinde neu …');
    ApiResult c;
    try {
      c = await api.get('/servers/$serverId/console');
    } on ApiError catch (e) {
      onStatusText?.call(e.message);
      return;
    }
    final socket = c.data['socket'] as String?;
    final token = c.data['token'] as String?;
    if (socket == null || token == null) {
      onStatusText?.call('Verbindung fehlgeschlagen.');
      return;
    }
    try {
      final ch = WebSocketChannel.connect(Uri.parse(socket));
      _channel = ch;
      _sub = ch.stream.listen(
        (dynamic raw) => _handle(raw, token),
        onDone: _handleClose,
        onError: (Object _) => _handleClose(),
        cancelOnError: false,
      );
      ch.sink.add(jsonEncode({'event': 'auth', 'args': [token]}));
    } catch (_) {
      _handleClose();
    }
  }

  void _handle(dynamic raw, String token) {
    Map<String, dynamic> d;
    try {
      final decoded = jsonDecode(raw as String);
      if (decoded is! Map<String, dynamic>) return;
      d = decoded;
    } catch (_) {
      return;
    }
    final event = d['event'] as String?;
    final args = d['args'] as List?;
    switch (event) {
      case 'auth success':
        _tries = 0;
        onConnected?.call();
        onStatusText?.call('Live verbunden');
        _channel?.sink.add(jsonEncode({'event': 'send logs', 'args': [null]}));
      case 'console output':
      case 'install output':
        if (args != null && args.isNotEmpty) {
          onOutput?.call((args.first ?? '').toString());
        }
      case 'status':
        if (args != null && args.isNotEmpty) {
          onStatusKey?.call((args.first ?? '').toString());
        }
      case 'daemon message':
        if (args != null && args.isNotEmpty) {
          onDaemonMessage?.call((args.first ?? '').toString());
        }
      case 'token expiring':
      case 'token expired':
        _refreshToken();
    }
  }

  Future<void> _refreshToken() async {
    try {
      final c = await api.get('/servers/$serverId/console');
      final token = c.data['token'] as String?;
      if (token != null) {
        _channel?.sink.add(jsonEncode({'event': 'auth', 'args': [token]}));
      }
    } catch (_) {}
  }

  void _handleClose() {
    if (_closed) return;
    _channel = null;
    _sub = null;
    _tries += 1;
    if (_tries > 3) {
      onStatusText?.call('Verbindung verloren. Zurück und nochmal öffnen.');
      return;
    }
    onStatusText?.call('Verbinde neu …');
    _retry = Timer(Duration(milliseconds: 2000 * _tries), connect);
  }

  /// Befehl senden: WS, sonst Fallback `POST /command` wie in der Alt-App.
  /// Liefert true, wenn der Behälter den Befehl spiegeln soll (Echo).
  Future<bool> sendCommand(String command) async {
    final ch = _channel;
    if (ch != null) {
      ch.sink.add(jsonEncode({'event': 'send command', 'args': [command]}));
      return true;
    }
    await api.post('/servers/$serverId/command', body: {'command': command});
    return true;
  }

  void close() {
    _closed = true;
    _retry?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _channel = null;
  }
}
