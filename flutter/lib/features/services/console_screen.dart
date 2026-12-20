import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/network/console_socket.dart';
import '../../core/providers.dart';
import '../../design/shared/app_colors.dart';
import '../../design/shared/ui.dart';

/// Live-Konsole (`GET /servers/{id}/console` + WebSocket) – Ausgabe,
/// Statuszeile und Befehlskomposition wie `consoleScreen()` der Alt-App.
class ConsoleScreen extends ConsumerStatefulWidget {
  const ConsoleScreen({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ConsoleScreen> createState() => _ConsoleScreenState();
}

class _ConsoleScreenState extends ConsumerState<ConsoleScreen> {
  final List<String> _lines = [];
  final List<bool> _muted = [];
  final _scroll = ScrollController();
  final _input = TextEditingController();
  String _status = 'Verbinde …';
  ConsoleSocket? _socket;

  static final _ansi = RegExp(r'\x1b\[[0-9;]*m');

  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    _socket?.close();
    _socket = ConsoleSocket(
      api: ref.read(apiClientProvider),
      serverId: '${widget.serverId}',
      onConnected: () {
        if (mounted) setState(_lines.clear);
      },
      onStatusText: (t) {
        if (mounted) setState(() => _status = t);
      },
      onOutput: (txt) => _add(txt, false),
      onStatusKey: (key) =>
          _add('[${kServerStates[key] ?? key}]', true),
      onDaemonMessage: (msg) => _add('[$msg]', true),
    )..connect();
  }

  void _add(String txt, bool muted) {
    final cleaned = txt.replaceAll(_ansi, '').replaceAll('\r', '');
    if (!mounted) return;
    setState(() {
      // Am unteren Rand? Dann nach unten scrollen.
      var stick = true;
      if (_scroll.hasClients) {
        stick = _scroll.position.maxScrollExtent - _scroll.offset < 40;
      }
      _lines.add(cleaned);
      _muted.add(muted);
      while (_lines.length > 1000) {
        _lines.removeAt(0);
        _muted.removeAt(0);
      }
      if (stick) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.jumpTo(_scroll.position.maxScrollExtent);
          }
        });
      }
    });
  }

  Future<void> _send() async {
    final v = _input.text.trim();
    if (v.isEmpty) return;
    try {
      final echo = await _socket!.sendCommand(v);
      HapticFeedback.lightImpact();
      _input.clear();
      if (echo) _add('> $v', true);
    } on ApiError catch (e) {
      if (mounted) await showToast(context, e.message, error: true);
    }
  }

  @override
  void dispose() {
    _socket?.close();
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AdaptiveScaffold(
      appBar: AdaptiveAppBar(
            title: 'Konsole',
          ),
      body: Column(
        children: [
          Padding(
            padding: glassListPadding(context, top: 4, bottom: 8, hasTabBar: true),
            child: Row(
              children: [
                Icon(
                  _status == 'Live verbunden'
                      ? Icons.circle
                      : Icons.circle_outlined,
                  size: 10,
                  color: _status == 'Live verbunden'
                      ? BrandColors.success
                      : BrandColors.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _status,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: BrandColors.muted),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF070B16),
                borderRadius: BorderRadius.circular(16),
              ),
              child: ListView.builder(
                controller: _scroll,
                itemCount: _lines.length,
                itemBuilder: (context, i) => Text(
                  _lines[i],
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.5,
                    color: _muted[i]
                        ? BrandColors.muted
                        : const Color(0xFFD7DEEA),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    maxLength: 500,
                    textInputAction: TextInputAction.send,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: const TextStyle(fontFamily: 'monospace'),
                    decoration: const InputDecoration(
                      counterText: '',
                      hintText: 'Befehl, z. B. say Hallo',
                      hintStyle: TextStyle(fontFamily: 'monospace'),
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filled(
                  onPressed: _send,
                  tooltip: 'Senden',
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
