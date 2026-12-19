import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Aufzeichnender HttpClientAdapter für Vertragstests.
///
/// Liest den Request-Body genau EINMAL (Single-Stream) und reicht ihn
/// als Text an den Handler weiter.
class RecordingAdapter implements HttpClientAdapter {
  RecordingAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options, String? bodyText)
      handler;

  /// Alle Anfragen in Reihenfolge.
  final requests = <RecordedRequest>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    String? bodyText;
    if (requestStream != null) {
      final bytes = await requestStream.fold<List<int>>(
        <int>[],
        (acc, chunk) => acc..addAll(chunk),
      );
      bodyText = utf8.decode(bytes, allowMalformed: true);
    }
    final req = RecordedRequest(options, bodyText);
    requests.add(req);
    return handler(options, bodyText);
  }

  @override
  void close({bool force = false}) {}
}

class RecordedRequest {
  RecordedRequest(this.options, this.bodyText);
  final RequestOptions options;
  final String? bodyText;

  Map<String, dynamic>? get bodyJson => bodyText == null || bodyText!.isEmpty
      ? null
      : jsonDecode(bodyText!) as Map<String, dynamic>;
}

/// JSON-Antwort mit gegebenem Status.
ResponseBody jsonResponse(int status, Object? body) => ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
