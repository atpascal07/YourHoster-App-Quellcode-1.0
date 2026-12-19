import 'dart:convert';

import 'package:dio/dio.dart';

import '../storage/token_store.dart';
import 'api_error.dart';

/// Ergebnis eines erfolgreichen API-Aufrufs.
///
/// [status] ist der HTTP-Status (wichtig für das 202-Sonderformat des
/// Panel-Logins), [data] der geparste JSON-Body – bei leerer oder
/// ungültiger Antwort ein leeres Map, so wie `fetch()` + `res.json()`
/// es in der Alt-App tun.
class ApiResult {
  const ApiResult(this.status, this.data);

  final int status;
  final Map<String, dynamic> data;
}

/// Zentrale API-Schicht. Es gibt genau einen ApiClient in der App.
///
/// Verhält sich exakt wie die `fetch()`-Hülle der Alt-App:
/// * Header: `Accept: application/json`, bei Body `Content-Type: application/json`,
///   mit Token `Authorization: Bearer <token>`; Multipart ohne eigenen Content-Type.
/// * Kein Timeout, kein Retry (Browser-Verhalten).
/// * Netzwerkfehler → `ApiError(offline)`.
/// * HTTP 401 mit gesetztem Token → Abmeldung (`onUnauthorized`) + Fehler.
/// * Alle anderen Nicht-2xx (außer 202, das ein Erfolg ist) →
///   Meldung aus `errors.*[0]` ‖ `message` ‖ Default.
class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.tokenStore,
    HttpClientAdapter? adapter,
  }) {
    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        // Statuscodes selbst behandeln wie fetch() – kein Dio-Werfen bei 4xx.
        validateStatus: (_) => true,
        responseType: ResponseType.json,
      ),
    );
    if (adapter != null) {
      _dio.httpClientAdapter = adapter;
    }
    _dio.interceptors.add(
      InterceptorsWrapper(onRequest: (options, handler) {
        options.headers[Headers.acceptHeader] = 'application/json';
        final t = token;
        if (t != null && t.isNotEmpty) {
          options.headers[Headers.authorizationHeader] = 'Bearer $t';
        }
        // Content-Type nur bei Body setzen – und nie bei Multipart
        // (Dio setzt dann die Boundary selbst), wie in der Alt-App.
        if (options.data != null && options.data is! FormData) {
          options.headers[Headers.contentTypeHeader] = Headers.jsonContentType;
        }
        handler.next(options);
      }),
    );
  }

  final String baseUrl;
  final TokenStore tokenStore;
  late final Dio _dio;

  /// Aktuelles Bearer-Token (in-memory, wie `token` in `www/app.js`).
  String? token;

  /// Wird bei HTTP 401 mit gesetztem Token aufgerufen (Abmeldung).
  Future<void> Function()? onUnauthorized;

  Future<ApiResult> get(String path) => _send('GET', path);

  Future<ApiResult> post(String path, {Object? body}) =>
      _send('POST', path, body: body);

  Future<ApiResult> put(String path, {Object? body}) =>
      _send('PUT', path, body: body);

  Future<ApiResult> patch(String path, {Object? body}) =>
      _send('PATCH', path, body: body);

  Future<ApiResult> delete(String path) => _send('DELETE', path);

  /// Multipart-Upload (Avatar) – entspricht `apiForm()` der Alt-App:
  /// nur Accept + Authorization, kein 401-Sonderfall, kein Content-Type.
  Future<ApiResult> sendForm(String path, FormData form) =>
      _send('POST', path, body: form, handleUnauthorized: false);

  Future<ApiResult> _send(
    String method,
    String path, {
    Object? body,
    bool handleUnauthorized = true,
  }) async {
    Response<dynamic> res;
    try {
      res = await _dio.request<dynamic>(
        path,
        data: body,
        options: Options(method: method),
      );
    } on DioException catch (e) {
      final resp = e.response;
      if (resp == null) {
        throw ApiError('Keine Verbindung. Prüfe dein Internet.', offline: true);
      }
      return _finish(
        resp.statusCode ?? 0,
        resp.data,
        handleUnauthorized: handleUnauthorized,
      );
    }
    return _finish(
      res.statusCode ?? 0,
      res.data,
      handleUnauthorized: handleUnauthorized,
    );
  }

  Future<ApiResult> _finish(
    int status,
    dynamic raw, {
    required bool handleUnauthorized,
  }) async {
    final data = _asJson(raw);
    if (status == 401 && token != null && handleUnauthorized) {
      token = null;
      await tokenStore.delete();
      await onUnauthorized?.call();
      throw ApiError('Bitte melde dich neu an.', status: 401, data: data);
    }
    // 202 liegt im 2xx-Bereich und ist wie in der Alt-App ein Erfolg.
    if (status < 200 || status > 299) {
      throw ApiError(_serverMessage(data), status: status, data: data);
    }
    return ApiResult(status, data);
  }

  static Map<String, dynamic> _asJson(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {
        // leere/ungültige Antwort → {} wie in der Alt-App
      }
    }
    return <String, dynamic>{};
  }

  /// Fehlermeldung genau wie in `api()`: erstes Element des ersten
  /// `errors`-Feldes, sonst `message`, sonst der Generictext.
  static String _serverMessage(Map<String, dynamic> data) {
    final errors = data['errors'];
    if (errors is Map && errors.isNotEmpty) {
      final first = errors.values.first;
      if (first is List && first.isNotEmpty && first.first != null) {
        return first.first.toString();
      }
    }
    final message = data['message'];
    if (message != null && message.toString().isNotEmpty) {
      return message.toString();
    }
    return 'Etwas ist schiefgelaufen.';
  }
}
