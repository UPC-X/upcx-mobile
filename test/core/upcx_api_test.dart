import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';

void main() {
  testWidgets(
    'the response body cannot keep a request pending past its deadline',
    (tester) async {
      final body = StreamController<List<int>>();
      final api = UpcxApi(client: _StreamingClient(body.stream));
      var settled = false;
      Object? failure;
      final request = api
          .call('/meta')
          .then<void>(
            (_) {
              settled = true;
            },
            onError: (Object error) {
              settled = true;
              failure = error;
            },
          );
      try {
        await tester.pump();
        await tester.pump(const Duration(seconds: 21));
        expect(settled, isTrue);
        expect(failure, isA<TimeoutException>());
      } finally {
        body.add(utf8.encode('{}'));
        await body.close();
        await request;
        api.close();
      }
    },
  );

  test('preserves request correlation and the server retry window', () async {
    final api = UpcxApi(
      client: MockClient(
        (request) async => http.Response(
          jsonEncode({'message': 'Espera.', 'code': 'request.rate_limited'}),
          429,
          headers: {
            'Retry-After': '37',
            'X-Request-Id': 'synthetic-request-id',
          },
        ),
      ),
    );
    try {
      await api.call(
        '/support',
        method: 'POST',
        body: {'subject': 'Demo', 'body': 'Question'},
      );
      fail('Expected a rate limit');
    } on ApiException catch (error) {
      expect(error.retryAfterSeconds, 37);
      expect(error.requestId, 'synthetic-request-id');
      expect(userMessage(error), 'Espera.\nReintenta en 37 s.');
      expect(
        userMessage(ApiException('Espera.', 429, null, 3412)),
        'Espera.\nReintenta en 57 min.',
      );
    } finally {
      api.close();
    }
  });
  test(
    'selected English locale also reaches email, errors and metadata requests',
    () async {
      final headers = <String>[];
      final api = UpcxApi(
        client: MockClient((request) async {
          headers.add(request.headers['Accept-Language']!);
          return http.Response('{}', 200);
        }),
      )..language = 'en-US';
      await api.call(
        '/auth/forgot',
        method: 'POST',
        body: {'email': 'synthetic@upc.edu.pe'},
      );
      await api.call('/meta');
      expect(headers, ['en-US', 'en-US']);
    },
  );
  test('sends the mobile header, bearer token and query parameters', () async {
    late http.BaseRequest seen;
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode([]),
          200,
          headers: {'X-Total-Count': '7'},
        );
      }),
    )..token = 'abc';

    final response = await api.send(
      '/listings',
      query: {'q': 'libro', 'limit': '20'},
    );

    expect(
      seen.url.toString(),
      'http://api.test/api/listings?q=libro&limit=20',
    );
    expect(seen.headers['X-UPCX-Client'], 'mobile');
    expect(seen.headers['Accept-Language'], 'es-419');
    expect(seen.headers['Authorization'], 'Bearer abc');
    expect(response.header('x-total-count'), '7');
  });

  test('API error bodies surface their message and status', () async {
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'message': 'Código incorrecto.',
            'code': 'challenge.invalid',
          }),
          400,
        ),
      ),
    );

    await expectLater(
      api.call(
        '/auth/verify',
        method: 'POST',
        body: {'challengeId': 'x', 'code': '000000'},
      ),
      throwsA(
        isA<ApiException>()
            .having((e) => e.message, 'message', 'Código incorrecto.')
            .having((e) => e.status, 'status', 400)
            .having((e) => e.code, 'code', 'challenge.invalid'),
      ),
    );
  });

  test('server failures without a message get a readable fallback', () async {
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async => http.Response('<html>', 503)),
    );

    await expectLater(
      api.call('/meta'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          contains('no responde'),
        ),
      ),
    );
  });

  test('a 401 during a signed-in session triggers onUnauthorized', () async {
    var expired = false;
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient(
        (request) async =>
            http.Response(jsonEncode({'message': 'Sesión requerida.'}), 401),
      ),
    )..token = 'abc';
    api.onUnauthorized = () => expired = true;

    await expectLater(api.call('/auth/me'), throwsA(isA<ApiException>()));
    expect(expired, isTrue);
  });

  test('an email quota explains itself without a support code', () {
    expect(
      userMessage(
        ApiException('Hoy ya no podemos.', 503, 'mail.daily_quota', null, 'r1'),
      ),
      'Hoy ya no podemos.',
    );
    expect(
      userMessage(
        ApiException('Se agotó el mes.', 503, 'mail.monthly_quota', null, 'r2'),
      ),
      'Se agotó el mes.\nEncuentra Ayuda en app.upcx.tech/ayuda.',
    );
    expect(
      userMessage(
        ApiException('No se pudo.', 503, 'mail.unavailable', null, 'r3'),
      ),
      'No se pudo.\nCódigo para soporte: r3',
    );
  });

  test('only a refusal for the terms asks for them', () async {
    var code = 'contact.closed';
    var asked = 0;
    final api = UpcxApi(
      client: MockClient(
        (request) async =>
            http.Response(jsonEncode({'message': 'No.', 'code': code}), 403),
      ),
    )..onTermsRequired = () => asked++;

    await expectLater(api.call('/x'), throwsA(isA<ApiException>()));
    expect(asked, 0);

    code = 'terms.acceptance_required';
    await expectLater(api.call('/x'), throwsA(isA<ApiException>()));
    expect(asked, 1);
    api.close();
  });

  test('image URLs point at the public image endpoint', () {
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async => http.Response('{}', 200)),
    );

    expect(api.image('img-1'), 'http://api.test/api/images/img-1');
  });
}

class _StreamingClient extends http.BaseClient {
  _StreamingClient(this.body);
  final Stream<List<int>> body;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(body, 200);
}
