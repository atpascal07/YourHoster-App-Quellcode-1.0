import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Sichere Token-Speicherung (iOS Keychain, Android Keystore).
///
/// Ersetzt die Preferences-Speicherung der Alt-App rein clientseitig –
/// Auth-Mechanismus (Bearer-Token aus `POST /login`) bleibt identisch.
class TokenStore {
  TokenStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'token';

  final FlutterSecureStorage _storage;

  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      return null;
    }
  }

  Future<void> write(String value) async {
    try {
      await _storage.write(key: _key, value: value);
    } catch (_) {}
  }

  Future<void> delete() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }
}

/// In-Memory-Variante für Tests.
class InMemoryTokenStore extends TokenStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;

  @override
  Future<void> delete() async => value = null;
}
