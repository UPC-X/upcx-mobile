import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';
import 'package:upcx_mobile/core/session/summary_controller.dart';
import 'package:upcx_mobile/features/notifications/notifications_screen.dart';

import '../../support/fixtures.dart';

void main() {
  testWidgets('notifications show activity and update the exact unread count', (
    tester,
  ) async {
    var unread = 201;
    Map? readBody;
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/summary')) {
          return jsonResponse({
            'unread_notifications': unread,
            'unread_conversations': 2,
            'unread_messages': 5,
          });
        }
        if (request.method == 'POST') {
          readBody = jsonDecode(request.body) as Map;
          unread = 0;
          return jsonResponse({'message': 'Leído'});
        }
        return jsonResponse([
          {
            'id': 'notification-1',
            'kind': 'deal_expired',
            'conversation_id': null,
            'deal_id': null,
            'actor_id': null,
            'actor_name': null,
            'listing_title': 'Libro sintético',
            'read_at': null,
            'created_at': '2026-10-21T12:00:00Z',
          },
        ]);
      }),
    );
    final summary = SummaryController(api);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<UpcxApi>.value(value: api),
          ChangeNotifierProvider<SummaryController>.value(value: summary),
        ],
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notificaciones'), findsOneWidget);
    expect(find.text('201 sin leer'), findsOneWidget);
    expect(find.text('El encuentro venció'), findsOneWidget);
    expect(find.textContaining('Libro sintético'), findsOneWidget);
    await tester.tap(find.text('Marcar todas leídas'));
    await tester.pumpAndSettle();
    expect(readBody, isEmpty);
    expect(find.text('Estás al día'), findsOneWidget);
    expect(summary.value.unreadNotifications, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    summary.dispose();
    api.close();
  });

  testWidgets('the notifications button name follows the selected language', (
    tester,
  ) async {
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((_) async => jsonResponse({})),
    );
    final summary = SummaryController(api);
    addTearDown(() {
      currentLanguage = 'es';
      summary.dispose();
      api.close();
    });
    Widget app(Locale locale) => ChangeNotifierProvider.value(
      value: summary,
      child: MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('es', '419'), Locale('en', 'US')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        // A const child: its parent alone cannot rebuild it on a language change.
        home: const Scaffold(body: NotificationsButton()),
      ),
    );
    currentLanguage = 'es';
    await tester.pumpWidget(app(const Locale('es', '419')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Notificaciones'), findsOneWidget);
    currentLanguage = 'en';
    await tester.pumpWidget(app(const Locale('en', 'US')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Notifications'), findsOneWidget);
  });
}
