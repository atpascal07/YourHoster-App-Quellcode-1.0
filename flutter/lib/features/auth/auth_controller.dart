import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_error.dart';
import '../../core/models/user.dart';
import '../../core/providers.dart';
import '../../core/storage/token_store.dart';
import '../../core/utils/device_name.dart';

enum AuthStatus { unknown, unauthenticated, authenticated }

class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.loading = false,
    this.error,
    this.twoFactorPending = false,
  });

  final AuthStatus status;

  /// Nach Login vorhanden; nach Neustart erst nach `/me` (wie `me` in der Alt-App).
  final User? user;
  final bool loading;
  final String? error;

  /// true, wenn das Panel mit HTTP 202 den 2FA-Code angefordert hat.
  final bool twoFactorPending;

  AuthState copyWith({
    AuthStatus? status,
    User? user,
    bool? loading,
    String? error,
    bool clearError = false,
    bool? twoFactorPending,
  }) =>
      AuthState(
        status: status ?? this.status,
        user: user ?? this.user,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        twoFactorPending: twoFactorPending ?? this.twoFactorPending,
      );
}

/// Session-Verwaltung – Logik identisch zu `loginScreen()`/`signOut()`
/// der Alt-App: Token speichern, 202-Zweistufen-Login, 401-Abmeldung.
class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future.microtask(restore);
    return const AuthState(status: AuthStatus.unknown);
  }

  ApiClient get _api => ref.read(apiClientProvider);
  TokenStore get _store => ref.read(tokenStoreProvider);

  /// Start: Token vorhanden? → Session wiederherstellen (ohne `/me`,
  /// genau wie `start()` der Alt-App).
  Future<void> restore() async {
    final token = await _store.read();
    if (token == null || token.isEmpty) {
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }
    _api.token = token;
    state = const AuthState(status: AuthStatus.authenticated);
  }

  /// Login mit optionalem 2FA-Code. Gibt true bei vollständigem Erfolg.
  Future<bool> login({
    required String email,
    required String password,
    String? code,
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final body = <String, dynamic>{
        'email': email.trim(),
        'password': password,
        'device': await deviceName(),
      };
      final trimmedCode = code?.trim();
      if (trimmedCode != null && trimmedCode.isNotEmpty) {
        body['code'] = trimmedCode;
      }
      final res = await _api.post('/login', body: body);
      if (res.status == 202 && res.data['two_factor'] == true) {
        state = state.copyWith(loading: false, twoFactorPending: true);
        return false;
      }
      final token = res.data['token'];
      if (token is! String || token.isEmpty) {
        state = state.copyWith(loading: false, error: 'Ungültige Antwort des Panels.');
        return false;
      }
      await _store.write(token);
      _api.token = token;
      final rawUser = res.data['user'];
      state = AuthState(
        status: AuthStatus.authenticated,
        user: rawUser is Map
            ? User.fromJson(Map<String, dynamic>.from(rawUser))
            : null,
      );
      return true;
    } on ApiError catch (e) {
      // Manche Fehlerwege liefern two_factor im Fehler-Body (wie Alt-App).
      if (e.data?['two_factor'] == true) {
        state = state.copyWith(loading: false, twoFactorPending: true);
        return false;
      }
      state = state.copyWith(loading: false, error: e.message);
      return false;
    }
  }

  /// Abmeldung (bewusst) – `POST /logout`, dann Login-Screen.
  Future<void> logout() async {
    final hadToken = _api.token != null;
    if (hadToken) {
      try {
        await _api.post('/logout', body: <String, dynamic>{});
      } catch (_) {
        // Alt-App: Fehler ignorieren, trotzdem abmelden
      }
    }
    _api.token = null;
    await _store.delete();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  /// Session abgelaufen (HTTP 401) – wie `signOut(true)`: Token aus
  /// Speicher und Client entfernen, dann Login-Screen mit Meldung.
  Future<void> sessionExpired() async {
    _api.token = null;
    await _store.delete();
    state = const AuthState(
      status: AuthStatus.unauthenticated,
      error: 'Bitte melde dich neu an.',
    );
  }

  /// Profil aktualisieren (nach `/me` oder Profil-Speichern).
  void setUser(User user) {
    state = state.copyWith(user: user);
  }

  /// Fehler quittieren (z. B. nach Anzeige auf dem Login-Screen).
  void clearError() {
    if (state.error != null) {
      state = state.copyWith(clearError: true);
    }
  }
}

final authProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);
