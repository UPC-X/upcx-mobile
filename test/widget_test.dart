import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/api.dart';

void main() {
  test(
    'mobile client sends session as bearer and preserves server error',
    () async {
      final api = UpcxApi(
        client: MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer session-test');
          expect(request.headers['X-UPCX-Client'], 'mobile');
          return http.Response(
            '{"message":"Esta acción no corresponde a tu cuenta."}',
            403,
          );
        }),
      );
      api.token = 'session-test';
      await expectLater(
        api.call('/conversations/test'),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
      );
      api.close();
    },
  );
  test('mobile client handles successful JSON response', () async {
    final api = UpcxApi(
      client: MockClient(
        (request) async => http.Response('[{"title":"Calculadora"}]', 200),
      ),
    );
    expect((await api.call('/listings'))[0]['title'], 'Calculadora');
    api.close();
  });
}
