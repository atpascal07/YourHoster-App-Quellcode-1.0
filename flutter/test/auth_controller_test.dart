import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yourhoster_app/core/config.dart';
import 'package:yourhoster_app/core/providers.dart';
import 'package:yourhoster_app/core/storage/token_store.dart';
import 'package:yourhoster_app/features/auth/auth_controller.dart';

import 'test_helpers.dart';

typedef _Responder = Future<(int, Map<String, dynamic>?)> Function(
  String path,
  Map<String, dynamic>? body,
);

void main() {
  late ProviderContainer container;
  late InMemoryTokenStore store;
  late RecordingAdapter adapter;

  Future<void> setup(_Responder responder) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    store = InMemoryTokenStore();
    adapter = RecordingAdapter((o, bodyText) async {
      final body = bodyText == null || bodyText.isEmpty
          ? null
          : jsonDecode(bodyText) as Map<String, dynamic>;
      final (status, respBody) = await responder(o.path, body);
      return jsonResponse(status, respBody);
    });
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        tokenStoreProvider.overrideWithValue(store),
        apiClientProvider.overrideWithValue(createApiClient(
          tokenStore: store,
          baseUrl: defaultApiBase,
          adapter: adapter,
        )),
      ],
    );
    addTearDown(container.dispose);
  }

  test('Login ohne 2FA speichert Token und wird authentifiziert', () async {
    await setup((path, body) async => (
          200,
          {
            'token': 'tok-1',
            'user': {'name': 'Test', 'email': 't@e.c'},
          },
        ));
    final auth = container.read(authProvider.notifier);
    final ok = await auth.login(email: 'a@b.c', password: 'geheim');
    expect(ok, isTrue);
    expect(container.read(authProvider).status, AuthStatus.authenticated);
    expect(container.read(authProvider).user?.name, 'Test');
    expect(store.value, 'tok-1');
    final loginReq =
        adapter.requests.firstWhere((r) => r.options.path == '/login');
    expect(loginReq.bodyJson?['email'], 'a@b.c');
    expect(loginReq.bodyJson?['device'], isA<String>());
    expect((loginReq.bodyJson ?? const {}).containsKey('code'), isFalse);
  });

  test('2FA: 202 → Code-Stufe → zweiter Login mit Code', () async {
    var calls = 0;
    await setup((path, body) async {
      calls += 1;
      if (calls == 1) return (202, {'two_factor': true});
      return (
        200,
        {
          'token': 'tok-2',
          'user': {'name': 'Test', 'email': 't@e.c'},
        },
      );
    });
    final auth = container.read(authProvider.notifier);
    final first = await auth.login(email: 'a@b.c', password: 'geheim');
    expect(first, isFalse);
    expect(container.read(authProvider).twoFactorPending, isTrue);
    expect(container.read(authProvider).loading, isFalse);

    final second =
        await auth.login(email: 'a@b.c', password: 'geheim', code: '123456');
    expect(second, isTrue);
    expect(container.read(authProvider).status, AuthStatus.authenticated);
    expect(container.read(authProvider).twoFactorPending, isFalse);
    final login2 =
        adapter.requests.where((r) => r.options.path == '/login').last;
    expect(login2.bodyJson?['code'], '123456');
  });

  test('Fehlermeldung wird angezeigt', () async {
    await setup((path, body) async =>
        (422, {'errors': {'email': ['Unbekanntes Konto.']}}));
    final auth = container.read(authProvider.notifier);
    final ok = await auth.login(email: 'x@y.z', password: 'falsch');
    expect(ok, isFalse);
    expect(container.read(authProvider).error, 'Unbekanntes Konto.');
    expect(container.read(authProvider).loading, isFalse);
  });

  test('Restore: vorhandene Session → authentifiziert', () async {
    await setup((path, body) async => (200, {'ok': true}));
    await store.write('gespeichert');
    final auth = container.read(authProvider.notifier);
    await auth.restore();
    expect(container.read(authProvider).status, AuthStatus.authenticated);
    expect(container.read(apiClientProvider).token, 'gespeichert');
  });

  test('sessionExpired → Abmeldung mit Meldung', () async {
    await setup((path, body) async => (200, {'ok': true}));
    await store.write('t');
    final auth = container.read(authProvider.notifier);
    await auth.restore();
    await auth.sessionExpired();
    final s = container.read(authProvider);
    expect(s.status, AuthStatus.unauthenticated);
    expect(s.error, 'Bitte melde dich neu an.');
    expect(store.value, isNull);
  });

  test('logout ruft /logout auf und löscht Token', () async {
    await setup((path, body) async => (200, {'ok': true}));
    await store.write('t');
    container.read(apiClientProvider).token = 't';
    final auth = container.read(authProvider.notifier);
    await auth.logout();
    expect(container.read(authProvider).status, AuthStatus.unauthenticated);
    expect(store.value, isNull);
    expect(adapter.requests.any((r) => r.options.path == '/logout'), isTrue);
  });
}
