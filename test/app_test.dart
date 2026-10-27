import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/app.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';

class _LocaleMemory implements LocaleStore {
  String? language;
  @override
  Future<String?> read() async => language;
  @override
  Future<void> write(String value) async {
    language = value;
  }
}

void main() {
  tearDown(() => currentLanguage = 'es');
  testWidgets(
    'the access language selector updates interface and OTP request together',
    (tester) async {
      final store = _LocaleMemory();
      final locales = LocaleController(store: store);
      String? requestLanguage;
      final api = UpcxApi(
        client: MockClient((request) async {
          requestLanguage = request.headers['Accept-Language'];
          return http.Response('{"challengeId":"challenge"}', 200);
        }),
      );
      await tester.pumpWidget(
        UpcxApp(api: api, tokens: MemoryTokenStore(), locales: locales),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Español'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English').last);
      await tester.pumpAndSettle();
      expect(find.text('Sign in with your UPC email'), findsOneWidget);
      expect(store.language, 'en');
      await tester.enterText(
        find.byType(TextFormField),
        'synthetic@upc.edu.pe',
      );
      await tester.ensureVisible(find.text('Send code'));
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();
      expect(requestLanguage, 'en-US');
      expect(find.text('Check your email'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      locales.dispose();
    },
  );
  testWidgets('visitors get access and Spanish date and time pickers', (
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

    final context = tester.element(find.text('Enviar código'));
    showDatePicker(
      context: context,
      initialDate: DateTime(2026, 10, 21),
      firstDate: DateTime(2026),
      lastDate: DateTime(2027),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cancelar'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 15, minute: 30),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cancelar'), findsOneWidget);
    expect(find.text('ACEPTAR'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
  });
}
