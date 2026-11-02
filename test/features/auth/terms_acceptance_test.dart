import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/app.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/models/models.dart';

import '../../support/fixtures.dart';

const _title = 'Acepta los términos de uso';

/// The real app with a signed-in session whose profile carries [termsAccepted];
/// [answer] takes the requests it wants, the shell's own reads are answered.
Future<UpcxApi> _openApp(
  WidgetTester tester, {
  bool? termsAccepted,
  http.Response? Function(http.Request request)? answer,
}) async {
  tester.view.physicalSize = const Size(384, 832);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final tokens = MemoryTokenStore();
  await tokens.write('token-sintetico');
  final api = UpcxApi(
    baseUrl: 'http://api.test',
    client: MockClient((request) async {
      final answered = answer?.call(request);
      if (answered != null) return answered;
      if (request.url.path == '/api/auth/me') {
        return jsonResponse({...profileJson, 'terms_accepted': ?termsAccepted});
      }
      return shellResponse(request);
    }),
  );
  await tester.pumpWidget(UpcxApp(api: api, tokens: tokens));
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  return api;
}

void _attempt(UpcxApi api) => unawaited(
  api
      .call('/listings/list-1/contact', method: 'POST')
      .then<void>((_) {}, onError: (Object _) {}),
);

http.Response? _refuseForTerms(http.Request request) => request.method == 'POST'
    ? jsonResponse({
        'message': 'Acepta los términos de uso vigentes para continuar.',
        'code': 'terms.acceptance_required',
      }, 403)
    : null;

void main() {
  testWidgets(
    'a session without the current terms asks first and records this version',
    (tester) async {
      Map? accepted;
      await _openApp(
        tester,
        termsAccepted: false,
        answer: (request) {
          if (request.url.path != '/api/me/terms') return null;
          accepted = jsonDecode(request.body) as Map;
          return jsonResponse({'message': 'Términos aceptados.'});
        },
      );
      expect(find.text(_title), findsOneWidget);

      await tester.tap(find.text('Acepto los términos'));
      await tester.pumpAndSettle();

      expect(accepted, {'version': currentTermsVersion});
      expect(find.text(_title), findsNothing);
      expect(find.text('Revisar términos'), findsNothing);
      expect(find.text('Perfil'), findsOneWidget);
    },
  );

  testWidgets('declining leaves a notice that opens the terms again', (
    tester,
  ) async {
    await _openApp(tester, termsAccepted: false);

    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();

    expect(find.text(_title), findsNothing);
    expect(find.text('Revisar términos'), findsOneWidget);

    await tester.tap(find.text('Revisar términos'));
    await tester.pumpAndSettle();

    expect(find.text(_title), findsOneWidget);
  });

  testWidgets('accepted terms and an API without the gate never ask', (
    tester,
  ) async {
    await _openApp(tester, termsAccepted: true);
    expect(find.text(_title), findsNothing);
    expect(find.text('Revisar términos'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());

    await _openApp(tester);
    expect(find.text(_title), findsNothing);
    expect(find.text('Revisar términos'), findsNothing);
  });

  testWidgets('an action refused for the terms asks for them on top', (
    tester,
  ) async {
    final api = await _openApp(
      tester,
      termsAccepted: true,
      answer: _refuseForTerms,
    );
    expect(find.text(_title), findsNothing);

    _attempt(api);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text(_title), findsOneWidget);

    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(find.text(_title), findsNothing);
    expect(find.text('Revisar términos'), findsOneWidget);

    _attempt(api);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text(_title), findsOneWidget);
  });

  testWidgets('refusals in a row open the terms once and do not reopen them', (
    tester,
  ) async {
    final api = await _openApp(
      tester,
      termsAccepted: true,
      answer: _refuseForTerms,
    );

    _attempt(api);
    _attempt(api);
    await tester.pump();
    await tester.pumpAndSettle();
    _attempt(api);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text(_title), findsOneWidget);

    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();

    expect(find.text(_title), findsNothing);
    expect(find.text('Perfil'), findsOneWidget);
  });

  testWidgets('a build with outdated terms cannot accept them and says why', (
    tester,
  ) async {
    await _openApp(
      tester,
      termsAccepted: false,
      answer: (request) => request.url.path == '/api/me/terms'
          ? jsonResponse({
              'message': 'Hay una versión más reciente de los términos.',
              'code': 'terms.version_outdated',
            }, 409)
          : null,
    );

    await tester.tap(find.text('Acepto los términos'));
    await tester.pumpAndSettle();

    expect(
      find.text('Hay una versión más reciente de los términos.'),
      findsOneWidget,
    );
    expect(find.text('Acepto los términos'), findsNothing);
    expect(find.text('Ahora no'), findsOneWidget);
  });

  testWidgets('a failed acceptance can be tried again', (tester) async {
    var attempts = 0;
    await _openApp(
      tester,
      termsAccepted: false,
      answer: (request) {
        if (request.url.path != '/api/me/terms') return null;
        attempts++;
        return attempts == 1
            ? jsonResponse({'message': 'Inténtalo de nuevo.'}, 500)
            : jsonResponse({'message': 'Términos aceptados.'});
      },
    );

    await tester.tap(find.text('Acepto los términos'));
    await tester.pumpAndSettle();
    expect(find.text('Inténtalo de nuevo.'), findsOneWidget);
    expect(find.text(_title), findsOneWidget);

    await tester.tap(find.text('Acepto los términos'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text(_title), findsNothing);
  });
}
