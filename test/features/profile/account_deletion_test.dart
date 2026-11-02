import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/app.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/features/chats/inbox_screen.dart';

import '../../support/fixtures.dart';

const _sendCode = 'Enviar código a mi correo';
const _confirm = 'Eliminar definitivamente';

/// Opens the real app signed in and walks to the deletion screen.
Future<MemoryTokenStore> _openDeletion(
  WidgetTester tester,
  http.Response? Function(http.Request request) answer,
) async {
  tester.view.physicalSize = const Size(384, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final tokens = MemoryTokenStore();
  await tokens.write('token-sintetico');
  final api = UpcxApi(
    baseUrl: 'http://api.test',
    client: MockClient(
      (request) async => answer(request) ?? shellResponse(request),
    ),
  );
  await tester.pumpWidget(UpcxApp(api: api, tokens: tokens));
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  await tester.tap(find.text('Perfil'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Eliminar mi cuenta'));
  await tester.pumpAndSettle();
  return tokens;
}

http.Response? _withCode(http.Request request, [int challenge = 1]) =>
    request.url.path == '/api/me/deletion/code'
    ? jsonResponse({'challengeId': 'challenge-$challenge'})
    : null;

void main() {
  testWidgets(
    'deleting explains the effects, needs the code and ends the session',
    (tester) async {
      Map? confirmed;
      final tokens = await _openDeletion(tester, (request) {
        if (request.url.path == '/api/me/deletion') {
          confirmed = jsonDecode(request.body) as Map;
          return jsonResponse({'message': 'Cuenta eliminada.'});
        }
        return _withCode(request);
      });

      expect(find.text('Qué se borra'), findsOneWidget);
      expect(find.text('Qué se conserva'), findsOneWidget);
      expect(find.text(_confirm), findsNothing);

      await tester.tap(find.text(_sendCode));
      await tester.pumpAndSettle();
      expect(find.textContaining(profileJson['email'] as String), findsWidgets);

      await tester.enterText(find.byType(TextField), '123');
      await tester.tap(find.text(_confirm));
      await tester.pumpAndSettle();
      expect(find.text('Ingresa los 6 dígitos del código.'), findsOneWidget);
      expect(confirmed, isNull);

      await tester.enterText(find.byType(TextField), '123456');
      await tester.tap(find.text(_confirm));
      await tester.pumpAndSettle();

      expect(confirmed, {'challengeId': 'challenge-1', 'code': '123456'});
      expect(await tokens.read(), isNull);
      expect(find.text('Tu cuenta fue eliminada'), findsOneWidget);
      expect(find.text('Enviar código'), findsOneWidget);
    },
  );

  testWidgets('open deals stop the deletion and lead to the conversations', (
    tester,
  ) async {
    final tokens = await _openDeletion(
      tester,
      (request) => request.url.path == '/api/me/deletion/code'
          ? jsonResponse({
              'message': 'Cancela o completa tus acuerdos abiertos.',
              'code': 'account.open_deals',
            }, 409)
          : null,
    );

    await tester.tap(find.text(_sendCode));
    await tester.pumpAndSettle();

    expect(
      find.text('Cancela o completa tus acuerdos abiertos.'),
      findsOneWidget,
    );
    expect(find.text(_confirm), findsNothing);
    expect(await tokens.read(), 'token-sintetico');

    await tester.tap(find.text('Ir a mis conversaciones'));
    await tester.pumpAndSettle();

    expect(find.byType(InboxScreen), findsOneWidget);
  });

  testWidgets('a wrong code keeps the session and a new code replaces it', (
    tester,
  ) async {
    var challenges = 0;
    final confirmations = <Map>[];
    final tokens = await _openDeletion(tester, (request) {
      if (request.url.path == '/api/me/deletion') {
        confirmations.add(jsonDecode(request.body) as Map);
        return confirmations.length == 1
            ? jsonResponse({
                'message': 'Código inválido o vencido.',
                'code': 'auth.code_invalid',
              }, 400)
            : jsonResponse({'message': 'Cuenta eliminada.'});
      }
      if (request.url.path == '/api/me/deletion/code') {
        return _withCode(request, ++challenges);
      }
      return null;
    });

    await tester.tap(find.text(_sendCode));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '000000');
    await tester.tap(find.text(_confirm));
    await tester.pumpAndSettle();

    expect(find.text('Código inválido o vencido.'), findsOneWidget);
    expect(await tokens.read(), 'token-sintetico');

    await tester.tap(find.text('Enviar otro código'));
    await tester.pumpAndSettle();

    expect(find.text('Código inválido o vencido.'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );

    await tester.enterText(find.byType(TextField), '654321');
    await tester.tap(find.text(_confirm));
    await tester.pumpAndSettle();

    expect(confirmations.last, {
      'challengeId': 'challenge-2',
      'code': '654321',
    });
    expect(await tokens.read(), isNull);
  });

  testWidgets(
    'the email quota message reaches the student as the API says it',
    (tester) async {
      await _openDeletion(
        tester,
        (request) => request.url.path == '/api/me/deletion/code'
            ? http.Response(
                jsonEncode({
                  'message': 'Hoy ya no podemos enviar más códigos.',
                  'code': 'mail.daily_quota',
                }),
                503,
                headers: {'X-Request-Id': 'solicitud-sintetica'},
              )
            : null,
      );

      await tester.tap(find.text(_sendCode));
      await tester.pumpAndSettle();

      expect(
        find.text('Hoy ya no podemos enviar más códigos.'),
        findsOneWidget,
      );
      expect(find.textContaining('solicitud-sintetica'), findsNothing);
    },
  );
}
