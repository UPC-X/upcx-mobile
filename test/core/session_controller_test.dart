import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/models/models.dart';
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

  group('terms of use', () {
    SessionController signedIn(
      Future<http.Response> Function(http.Request request) send,
    ) => SessionController(
      api: UpcxApi(baseUrl: 'http://api.test', client: MockClient(send)),
      tokens: MemoryTokenStore(),
    )..api.token = 'token-sintetico';

    test(
      'a session without them asks, and accepting records this build',
      () async {
        Map? body;
        final session = signedIn((request) async {
          if (request.url.path.endsWith('/me/terms')) {
            body = jsonDecode(request.body) as Map;
            return jsonResponse({'message': 'Términos aceptados.'});
          }
          return jsonResponse({...profileJson, 'terms_accepted': false});
        });

        await session.restore();
        expect(session.me?.termsAccepted, isFalse);
        expect(session.termsPrompt, isTrue);

        await session.acceptTerms();
        expect(body, {'version': currentTermsVersion});
        expect(session.me?.termsAccepted, isTrue);
        expect(session.me?.name, 'Ana Quispe');
        expect(session.termsPrompt, isFalse);
      },
    );

    test('an API without the gate asks for nothing', () async {
      final session = signedIn((request) async => jsonResponse(profileJson));

      await session.restore();

      expect(session.me?.termsAccepted, isTrue);
      expect(session.termsPrompt, isFalse);
    });

    test(
      'a refusal for them marks them pending, and signing out forgets it',
      () async {
        final session = signedIn((request) async {
          if (request.url.path.endsWith('/contact')) {
            return jsonResponse({
              'message': 'Acepta los términos de uso vigentes para continuar.',
              'code': 'terms.acceptance_required',
            }, 403);
          }
          return request.url.path.endsWith('/logout')
              ? jsonResponse({'message': 'ok'})
              : jsonResponse(profileJson);
        });
        await session.restore();
        var notified = 0;
        session.addListener(() => notified++);

        await expectLater(
          session.api.call('/listings/l1/contact', method: 'POST'),
          throwsA(isA<ApiException>()),
        );

        expect(session.me?.termsAccepted, isFalse);
        expect(session.termsPrompt, isTrue);
        expect(notified, 1);

        await session.signOut();
        expect(session.termsPrompt, isFalse);
      },
    );
  });

  group('account deletion', () {
    test('the code goes first, then the session ends and says so', () async {
      final requests = <String>[];
      Map? confirmed;
      final tokens = MemoryTokenStore();
      await tokens.write('token-sintetico');
      final session = SessionController(
        api: UpcxApi(
          baseUrl: 'http://api.test',
          client: MockClient((request) async {
            requests.add(request.url.path);
            if (request.url.path.endsWith('/me/deletion/code')) {
              return jsonResponse({'challengeId': 'challenge-1'});
            }
            if (request.url.path.endsWith('/me/deletion')) {
              confirmed = jsonDecode(request.body) as Map;
              return jsonResponse({'message': 'Cuenta eliminada.'});
            }
            return jsonResponse(profileJson);
          }),
        ),
        tokens: tokens,
      );
      await session.restore();
      expect(session.accountDeleted, isFalse);

      final challenge = await session.requestDeletionCode();
      expect(challenge, 'challenge-1');

      await session.deleteAccount(challenge, '123456');

      expect(confirmed, {'challengeId': 'challenge-1', 'code': '123456'});
      expect(session.status, SessionStatus.signedOut);
      expect(session.me, isNull);
      expect(session.accountDeleted, isTrue);
      expect(await tokens.read(), isNull);
      expect(requests, isNot(contains('/api/auth/logout')));
    });

    test('a refused code keeps the session', () async {
      final tokens = MemoryTokenStore();
      await tokens.write('token-sintetico');
      final session = SessionController(
        api: UpcxApi(
          baseUrl: 'http://api.test',
          client: MockClient(
            (request) async => request.url.path.endsWith('/me/deletion')
                ? jsonResponse({
                    'message': 'Código inválido o vencido.',
                    'code': 'auth.code_invalid',
                  }, 400)
                : jsonResponse(profileJson),
          ),
        ),
        tokens: tokens,
      );
      await session.restore();

      await expectLater(
        session.deleteAccount('challenge-1', '000000'),
        throwsA(isA<ApiException>()),
      );

      expect(session.status, SessionStatus.signedIn);
      expect(session.accountDeleted, isFalse);
      expect(await tokens.read(), 'token-sintetico');
    });

    test('signing in again clears the notice of a deleted account', () async {
      final session = SessionController(
        api: UpcxApi(
          baseUrl: 'http://api.test',
          client: MockClient((request) async {
            if (request.url.path.endsWith('/code/verify')) {
              return jsonResponse({'token': 'token-nuevo'});
            }
            return jsonResponse(profileJson);
          }),
        ),
        tokens: MemoryTokenStore(),
      )..accountDeleted = true;

      await session.verifyCode('challenge-1', '123456');

      expect(session.accountDeleted, isFalse);
    });
  });
}
