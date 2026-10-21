import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/features/support/support_screen.dart';

import '../../support/fixtures.dart';

void main() {
  test('ticket text keeps the API limits', () {
    expect(supportSubjectError('  '), 'Escribe un asunto.');
    expect(supportSubjectError('a' * 101), 'Usa hasta 100 caracteres.');
    expect(supportBodyError(''), 'Escribe el mensaje.');
    expect(supportSubjectError('Asunto'), isNull);
    expect(supportStatusLabel('reviewing'), 'en revisión');
  });

  testWidgets('a signed-in student receives a support number', (tester) async {
    Map? body;
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        body = jsonDecode(request.body) as Map;
        return jsonResponse({
          'id': 'ticket-1',
          'subject': 'Consulta',
          'status': 'open',
        });
      }),
    );
    await tester.pumpWidget(
      Provider<UpcxApi>.value(
        value: api,
        child: const MaterialApp(home: SupportScreen()),
      ),
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Asunto'),
      'Consulta',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Mensaje'),
      'Detalle sintético',
    );
    await tester.tap(find.text('Enviar consulta'));
    await tester.pumpAndSettle();

    expect(body, {'subject': 'Consulta', 'body': 'Detalle sintético'});
    expect(find.textContaining('ticket-1'), findsOneWidget);
    expect(find.textContaining('abierta'), findsOneWidget);
    api.close();
  });
}
