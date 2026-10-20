import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/app.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';

void main() {
  testWidgets('visitors without a session land on the access screen', (
    tester,
  ) async {
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async => http.Response('{}', 200)),
    );

    await tester.pumpWidget(UpcxApp(api: api, tokens: MemoryTokenStore()));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Tu campus. Más posibilidades.'),
      findsOneWidget,
    );
    expect(find.text('Enviar código'), findsOneWidget);
  });
}
