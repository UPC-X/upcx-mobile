import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/session/session_controller.dart';

import '../support/fixtures.dart';

void main() {
  test(
    'without a stored token the visitor is signed out, no request sent',
    () async {
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient(
          (request) async => throw StateError('no request expected'),
        ),
      );
      final session = SessionController(api: api, tokens: MemoryTokenStore());

      await session.restore();

      expect(session.status, SessionStatus.signedOut);
    },
  );

  test(
    'a stored token restores a signed-in session with the profile',
    () async {
      final tokens = MemoryTokenStore();
      await tokens.write('abc');
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer abc');
          return jsonResponse(profileJson);
        }),
      );
      final session = SessionController(api: api, tokens: tokens);

      await session.restore();

      expect(session.status, SessionStatus.signedIn);
      expect(session.me?.name, 'Ana Quispe');
    },
  );

  test('an expired token is forgotten and the visitor is signed out', () async {
    final tokens = MemoryTokenStore();
    await tokens.write('vencido');
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient(
        (request) async => jsonResponse({'message': 'Sesión requerida.'}, 401),
      ),
    );
    final session = SessionController(api: api, tokens: tokens);

    await session.restore();

    expect(session.status, SessionStatus.signedOut);
    expect(await tokens.read(), isNull);
    expect(api.token, isNull);
  });

  test('a network failure keeps the stored token and offers a retry', () async {
    final tokens = MemoryTokenStore();
    await tokens.write('abc');
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient(
        (request) async => throw http.ClientException('sin conexión'),
      ),
    );
    final session = SessionController(api: api, tokens: tokens);

    await session.restore();

    expect(session.status, SessionStatus.offline);
    expect(await tokens.read(), 'abc');
  });

  test(
    'verifying a code stores the mobile token and loads the profile',
    () async {
      final tokens = MemoryTokenStore();
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          if (request.url.path == '/api/auth/code/verify') {
            return jsonResponse({'token': 'nuevo'});
          }
          expect(request.headers['Authorization'], 'Bearer nuevo');
          return jsonResponse(profileJson);
        }),
      );
      final session = SessionController(api: api, tokens: tokens);

      await session.verifyCode(
        '6f1c2a2e-0000-4000-8000-000000000000',
        '123456',
      );

      expect(session.status, SessionStatus.signedIn);
      expect(await tokens.read(), 'nuevo');
    },
  );

  test('a session rejected mid-use signs the user out', () async {
    final tokens = MemoryTokenStore();
    await tokens.write('abc');
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        if (request.url.path == '/api/auth/me') {
          return jsonResponse(profileJson);
        }
        return jsonResponse({'message': 'Sesión requerida.'}, 401);
      }),
    );
    final session = SessionController(api: api, tokens: tokens);
    await session.restore();
    expect(session.status, SessionStatus.signedIn);

    await expectLater(api.call('/listings'), throwsA(isA<ApiException>()));

    expect(session.status, SessionStatus.signedOut);
    expect(await tokens.read(), isNull);
  });

  test(
    'signing out clears the session even when the server is unreachable',
    () async {
      final tokens = MemoryTokenStore();
      await tokens.write('abc');
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          if (request.url.path == '/api/auth/me') {
            return jsonResponse(profileJson);
          }
          throw http.ClientException('sin conexión');
        }),
      );
      final session = SessionController(api: api, tokens: tokens);
      await session.restore();

      await session.signOut();

      expect(session.status, SessionStatus.signedOut);
      expect(session.me, isNull);
      expect(await tokens.read(), isNull);
    },
  );
}
