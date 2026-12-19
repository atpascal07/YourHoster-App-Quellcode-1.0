import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/auth/auth_controller.dart';
import 'api/api_client.dart';
import 'config.dart';
import 'storage/token_store.dart';

/// In `main()` mit der echten Instanz überschrieben.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('In main() überschreiben'),
);

final tokenStoreProvider = Provider<TokenStore>((ref) => TokenStore());

/// Erzeugt einen ApiClient mit der Standard-Vertrags-Logik.
/// (Einzige Quelle für Konstruktion + 401-Verdrahtung – Tests nutzen sie auch.)
ApiClient createApiClient({
  required TokenStore tokenStore,
  required String baseUrl,
  HttpClientAdapter? adapter,
  Future<void> Function()? onUnauthorized,
}) {
  final client = ApiClient(baseUrl: baseUrl, tokenStore: tokenStore, adapter: adapter);
  client.onUnauthorized = onUnauthorized ??
      () async {
        client.token = null;
        await tokenStore.delete();
      };
  return client;
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final override = prefs.getString(apiOverrideKey);
  final baseUrl =
      (override == null || override.isEmpty) ? defaultApiBase : override;
  final tokenStore = ref.watch(tokenStoreProvider);
  return createApiClient(
    tokenStore: tokenStore,
    baseUrl: baseUrl,
    onUnauthorized: () async {
      await ref.read(authProvider.notifier).sessionExpired();
    },
  );
});
