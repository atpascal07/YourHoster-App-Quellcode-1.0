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
/// 3. `auth success` → `{event: 'send logs', args: [null]}` senden
/// 4. Events: `console output` / `install output` (Ausgabe),
///    `status`, `daemon message`, `token expiring|expired` → neuen
///    Token holen und erneut authentifizieren.
/// 5. Schließen: max. 3 Wiederverbindungsversuche, Backoff 2000×tries ms.
class ConsoleSocket {
  ConsoleSocket({
    required this.api,
    required this.serverId,
    this.onOutput,
    this.onStatusLine,
    this.onConnected,
    this.onConnectionLost,
  });

  final ApiClient api;
  final String serverId;

  /// Konsolazeile (bereits von ANSI-Codes bereinigt passiert das am UI).
  final void Function(String line)? onOutput;

  /// Statuszeile in eckigen Klammern (State/ Daemon).
  final void Function(String line)? onStatusLine;

  final void Function()? onConnected;
  final void Function()? onConnectionLost;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _retry;
  int _tries = 0;
  bool _closed = false;

  bool get isConnected => _channel != null && !_closed;

  Future<void> connect() async {
    if (_closed) return;
    ApiResult c;
    try {
      c = await api.get('/servers/$serverId/console');
    } on ApiError {
      _scheduleRetry();
      return;
    }
    final socket = c.data['socket'] as String?;
    final token = c.data['token'] as String?;
    if (socket == null || token == null) {
      _scheduleRetry();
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
        _channel?.sink.add(jsonEncode({'event': 'send logs', 'args': [null]}));
      case 'console output':
      case 'install output':
        if (args != null && args.isNotEmpty) {
          onOutput?.call((args.first ?? '').toString());
        }
      case 'status':
        if (args != null && args.isNotEmpty) {
          onStatusLine?.call('[${(args.first ?? '').toString()}]');
        }
      case 'daemon message':
        if (args != null && args.isNotEmpty) {
          onStatusLine?.call('[${(args.first ?? '').toString()}]');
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
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_closed) return;
    _tries += 1;
    if (_tries > 3) {
      onConnectionLost?.call();
      return;
    }
    _retry?.cancel();
    _retry = Timer(Duration(milliseconds: 2000 * _tries), connect);
  }

  /// Befehl senden (WS, sonst Fallback-Endpunkt wie in der Alt-App).
  Future<void> sendCommand(String command) async {
    final ch = _channel;
    if (ch != null) {
      ch.sink.add(jsonEncode({'event': 'send command', 'args': [command]}));
      return;
    }
    await api.post('/servers/$serverId/command', body: {'command': command});
  }

  void close() {
    _closed = true;
    _retry?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _channel = null;
  }
}
