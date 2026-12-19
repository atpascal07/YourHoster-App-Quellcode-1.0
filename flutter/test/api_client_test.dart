import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yourhoster_app/core/api/api_client.dart';
import 'package:yourhoster_app/core/api/api_error.dart';
import 'package:yourhoster_app/core/storage/token_store.dart';

import 'test_helpers.dart';

void main() {
  late InMemoryTokenStore store;

  /// Baut einen frischen Client mit gegebenem Handler und merkt sich
  /// den Adapter für Request-Assertions.
  late RecordingAdapter adapter;
  ApiClient clientWith(
    Future<ResponseBody> Function(RequestOptions o, String? body) handler, {
    String? token,
    Future<void> Function()? onUnauthorized,
  }) {
    adapter = RecordingAdapter(handler);
    store = InMemoryTokenStore();
    final c = ApiClient(
      baseUrl: 'https://yourhoster.at/api/v1/app',
      tokenStore: store,
      adapter: adapter,
    );
    c.token = token;
    c.onUnauthorized = onUnauthorized;
    return c;
  }

  Future<ResponseBody> okHandler(RequestOptions o, String? b) async =>
      jsonResponse(200, {'ok': true});

  group('Header', () {
    test('GET: Accept, kein Authorization ohne Token, kein Content-Type',
        () async {
      final c = clientWith(okHandler);
      final res = await c.get('/overview');
      expect(res.status, 200);
      final req = adapter.requests.single.options;
      expect(req.headers['accept'], 'application/json');
      expect(req.headers.containsKey('authorization'), isFalse);
      expect(req.headers.containsKey('content-type'), isFalse);
      expect(req.uri.toString(), 'https://yourhoster.at/api/v1/app/overview');
    });

    test('GET mit Token: Authorization Bearer', () async {
      final c = clientWith(okHandler, token: 'tok-abc');
      await c.get('/me');
      final req = adapter.requests.single.options;
      String? auth;
      for (final e in req.headers.entries) {
        if (e.key.toLowerCase() == 'authorization') {
          auth = e.value?.toString();
        }
      }
      expect(auth, 'Bearer tok-abc');
      expect(req.headers['accept'], 'application/json');
    });

    test('POST mit Body: Content-Type application/json + serialisierter Body',
        () async {
      final c = clientWith(okHandler);
      await c.post('/login', body: {'email': 'a@b.c', 'password': 'x'});
      final req = adapter.requests.single;
      expect(req.options.headers['content-type'], 'application/json');
      expect(req.bodyJson, {'email': 'a@b.c', 'password': 'x'});
      expect(
          req.options.uri.toString(), 'https://yourhoster.at/api/v1/app/login');
    });
  });

  group('Fehlerverhalten', () {
    test('422: Meldung aus errors.*[0]', () async {
      final c = clientWith((o, b) async => jsonResponse(422, {
            'errors': {
              'email': ['Die E-Mail ist ungültig.'],
              'password': ['Zu kurz.'],
            },
            'message': 'Validation failed',
          }));
      try {
        await c.post('/login', body: {'email': 'x'});
        fail('ApiError erwartet');
      } on ApiError catch (e) {
        expect(e.message, 'Die E-Mail ist ungültig.');
        expect(e.status, 422);
        expect(e.offline, isFalse);
      }
    });

    test('Fehler mit message, ohne errors', () async {
      final c = clientWith(
          (o, b) async => jsonResponse(500, {'message': 'Serverexplodiert'}));
      await expectLater(
        c.get('/overview'),
        throwsA(isA<ApiError>()
            .having((e) => e.message, 'message', 'Serverexplodiert')
            .having((e) => e.status, 'status', 500)),
      );
    });

    test('Fehler ohne Body: Generictext', () async {
      final c = clientWith((o, b) async => jsonResponse(500, null));
      await expectLater(
        c.get('/overview'),
        throwsA(isA<ApiError>()
            .having((e) => e.message, 'message', 'Etwas ist schiefgelaufen.')),
      );
    });

    test('Netzwerkfehler → offline', () async {
      final c = clientWith((o, b) async {
        throw DioException.connectionError(requestOptions: o, reason: 'down');
      });
      try {
        await c.get('/overview');
        fail('ApiError erwartet');
      } on ApiError catch (e) {
        expect(e.offline, isTrue);
        expect(e.message, 'Keine Verbindung. Prüfe dein Internet.');
      }
    });

    test('401 mit Token → Abmeldung + Meldung', () async {
      var called = false;
      final c = clientWith(
        (o, b) async => jsonResponse(401, {'message': 'Unauthenticated'}),
        token: 'alt',
      );
      c.onUnauthorized = () async {
        called = true;
        c.token = null;
        await store.delete();
      };
      await store.write('alt');
      try {
        await c.get('/me');
        fail('ApiError erwartet');
      } on ApiError catch (e) {
        expect(e.message, 'Bitte melde dich neu an.');
        expect(e.status, 401);
      }
      expect(called, isTrue);
      expect(c.token, isNull);
      expect(await store.read(), isNull);
    });

    test('202 ist ein Erfolg (2FA-Login)', () async {
      final c = clientWith(
          (o, b) async => jsonResponse(202, {'two_factor': true}));
      final res = await c.post('/login', body: {'email': 'a@b.c'});
      expect(res.status, 202);
      expect(res.data['two_factor'], isTrue);
    });

    test('sendForm: kein JSON-Content-Type, kein 401-Sonderfall', () async {
      var called = false;
      final c = clientWith(
        (o, b) async => jsonResponse(401, {'message': 'Unauthenticated'}),
        token: 't',
        onUnauthorized: () async => called = true,
      );
      final form = FormData.fromMap({
        'avatar': MultipartFile.fromBytes([1, 2, 3], filename: 'a.png'),
      });
      try {
        await c.sendForm('/account/avatar', form);
        fail('ApiError erwartet');
      } on ApiError catch (e) {
        expect(e.status, 401);
      }
      // apiForm der Alt-App meldet NICHT ab:
      expect(called, isFalse);
      expect(c.token, 't');
      final ct = adapter.requests.single.options.headers['content-type'];
      expect(
          ct == null || !ct.toString().startsWith('application/json'), isTrue);
    });
  });
}
