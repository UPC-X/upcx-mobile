import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';

void main() {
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
        '/auth/code/verify',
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

  test('image URLs point at the public image endpoint', () {
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async => http.Response('{}', 200)),
    );

    expect(api.image('img-1'), 'http://api.test/api/images/img-1');
  });
}
