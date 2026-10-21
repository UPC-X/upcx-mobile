import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/app.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';

void main() {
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
