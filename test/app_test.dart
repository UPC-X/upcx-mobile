import 'dart:async';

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
    'usage and privacy is public, offline and preserves the access draft',
    (tester) async {
      var calls = 0;
      final api = UpcxApi(
        client: MockClient((request) async {
          calls++;
          throw StateError('Public information must not contact the API');
        }),
      );
      await tester.pumpWidget(UpcxApp(api: api, tokens: MemoryTokenStore()));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'synthetic@upc.edu.pe',
      );
      await tester.ensureVisible(find.text('Información de uso y privacidad'));
      await tester.tap(find.text('Información de uso y privacidad'));
      await tester.pumpAndSettle();
      expect(find.text('Uso y privacidad'), findsOneWidget);
      expect(find.text('La comunidad UPC-X'), findsOneWidget);
      expect(calls, 0);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'synthetic@upc.edu.pe',
      );
      expect(calls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('keyboard submit cannot sign in twice while one is pending', (
    tester,
  ) async {
    final response = Completer<http.Response>();
    var requests = 0;
    final api = UpcxApi(
      client: MockClient((request) {
        requests++;
        return response.future;
      }),
    );
    await tester.pumpWidget(UpcxApp(api: api, tokens: MemoryTokenStore()));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'synthetic@upc.edu.pe',
    );
    await tester.enterText(
      find.byType(TextFormField).last,
      'contraseña-sintética',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    final sent = requests;
    response.complete(http.Response('{"message":"Prueba sintética"}', 503));
    await tester.pumpAndSettle();
    expect(sent, 1);
    await tester.pumpWidget(const SizedBox());
  });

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
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in with your UPC email'), findsOneWidget);
      expect(store.language, 'en');
      await tester.enterText(
        find.byType(TextFormField).first,
        'synthetic@upc.edu.pe',
      );
      await tester.ensureVisible(
        find.text('Forgot your password, or do not have one yet?'),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Forgot your password, or do not have one yet?'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();
      expect(requestLanguage, 'en-US');
      await tester.ensureVisible(find.text('Save and sign in'));
      expect(find.text('Save and sign in'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      locales.dispose();
    },
  );
  testWidgets('visitors get access and Spanish date and time pickers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(384, 832);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async => http.Response('{}', 200)),
    );

    await tester.pumpWidget(UpcxApp(api: api, tokens: MemoryTokenStore()));
    await tester.pumpAndSettle();

    expect(find.text('Tu campus.'), findsOneWidget);
    expect(find.text('Más posibilidades.'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);

    final context = tester.element(find.text('Entrar'));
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
