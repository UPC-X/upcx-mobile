import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';
import 'package:upcx_mobile/core/models/models.dart';
import 'package:upcx_mobile/core/session/session_controller.dart';
import 'package:upcx_mobile/core/session/summary_controller.dart';
import 'package:upcx_mobile/core/theme/upcx_theme.dart';
import 'package:upcx_mobile/features/chats/conversation_screen.dart';
import 'package:upcx_mobile/features/chats/deal_rules.dart';
import 'package:upcx_mobile/features/profile/public_profile_screen.dart';
import 'package:upcx_mobile/features/safety/student_safety_dialog.dart';

import '../../support/chat_fixtures.dart';
import '../../support/fixtures.dart';

const _name = 'Diego Mendoza';
const _closedByMe =
    'Bloqueaste a $_name, así que ya no pueden escribirse. El historial sigue disponible.';
const _closed =
    'Esta conversación ya no admite mensajes. El historial sigue disponible.';

void _tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(384, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openDialog(
  WidgetTester tester,
  Future<http.Response> Function(http.Request request) send, {
  bool blocked = false,
  ValueChanged<bool>? onBlockChanged,
  String? conversationId,
  String? messageId,
}) async {
  _tallScreen(tester);
  final api = UpcxApi(baseUrl: 'http://api.test', client: MockClient(send));
  addTearDown(api.close);
  await tester.pumpWidget(
    Provider.value(
      value: api,
      child: MaterialApp(
        theme: buildUpcxTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showStudentSafety(
                  context,
                  studentId: 'seller-1',
                  name: _name,
                  blocked: blocked,
                  onBlockChanged: onBlockChanged ?? (_) {},
                  conversationId: conversationId,
                  messageId: messageId,
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

/// A conversation as [myId] sees it. [send] answers the POST and DELETE
/// requests, and [thread] gives the conversation on each read.
Future<void> _openConversation(
  WidgetTester tester, {
  required Map<String, dynamic> Function() thread,
  String myId = 'buyer-1',
  Future<http.Response> Function(http.Request request)? send,
}) async {
  _tallScreen(tester);
  final api = UpcxApi(
    baseUrl: 'http://api.test',
    client: MockClient((request) async {
      if (request.method != 'GET' && !request.url.path.endsWith('/read')) {
        return send!(request);
      }
      if (request.url.path.endsWith('/read')) {
        return jsonResponse({'message': 'ok'});
      }
      if (request.url.path.endsWith('/list-1')) {
        return jsonResponse(listingJson('list-1'));
      }
      if (request.url.path.endsWith('/messages')) return jsonResponse([]);
      if (request.url.path.endsWith('/me/summary')) {
        return shellResponse(request);
      }
      return jsonResponse(thread());
    }),
  );
  final session = SessionController(api: api, tokens: MemoryTokenStore())
    ..me = Profile.fromJson({...profileJson, 'id': myId});
  final summary = SummaryController(api);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
    summary.dispose();
    api.close();
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider.value(value: api),
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider.value(value: summary),
      ],
      child: MaterialApp(
        theme: buildUpcxTheme(),
        home: const ConversationScreen(id: 'conv-1'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Map<String, dynamic> _publicProfile({bool blocked = false}) => {
  'id': 'seller-1',
  'name': _name,
  'rating': 0,
  'review_count': 0,
  'reviews': <Object>[],
  'blocked_by_me': blocked,
};

Future<void> _openProfile(
  WidgetTester tester, {
  required String myId,
  required Future<http.Response> Function(http.Request request) send,
}) async {
  _tallScreen(tester);
  final api = UpcxApi(baseUrl: 'http://api.test', client: MockClient(send));
  final session = SessionController(api: api, tokens: MemoryTokenStore())
    ..me = Profile.fromJson({...profileJson, 'id': myId});
  addTearDown(() {
    session.dispose();
    api.close();
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider.value(value: api),
        ChangeNotifierProvider.value(value: session),
      ],
      child: MaterialApp(
        theme: buildUpcxTheme(),
        home: const PublicProfileScreen(id: 'seller-1'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

T _button<T extends Widget>(WidgetTester tester, String label) =>
    tester.widget<T>(
      find
          .ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((widget) => widget is T),
          )
          .first,
    );

void main() {
  group('the dialog', () {
    testWidgets('reports with the reason, the detail and the message', (
      tester,
    ) async {
      String? path;
      Map? body;
      await _openDialog(
        tester,
        (request) async {
          path = request.url.path;
          body = jsonDecode(request.body) as Map;
          return jsonResponse({'id': 'recepcion-1', 'status': 'open'});
        },
        conversationId: 'conv-1',
        messageId: 'm-2',
      );
      expect(
        find.text('El reporte incluirá este mensaje como referencia.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Acoso'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Amenazas').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '  Mensajes agresivos  ');
      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();

      expect(path, '/api/students/seller-1/reports');
      expect(body, {
        'reason': 'threats',
        'detail': 'Mensajes agresivos',
        'conversationId': 'conv-1',
        'messageId': 'm-2',
      });
      expect(
        find.text('Recibimos tu reporte. Número de recepción: recepcion-1.'),
        findsOneWidget,
      );
      expect(_button<FilledButton>(tester, 'Enviar reporte').onPressed, isNull);
    });

    testWidgets('sends only the reason when nothing else applies', (
      tester,
    ) async {
      Map? body;
      await _openDialog(tester, (request) async {
        body = jsonDecode(request.body) as Map;
        return jsonResponse({'id': 'recepcion-2', 'status': 'open'});
      });
      expect(
        find.text('El reporte incluirá este mensaje como referencia.'),
        findsNothing,
      );

      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();

      expect(body, {'reason': 'harassment'});
    });

    testWidgets('a refused report stays editable and says why', (tester) async {
      await _openDialog(
        tester,
        (request) async => jsonResponse({
          'message': 'Ya tienes un reporte abierto sobre esta persona.',
          'code': 'report.person_already_open',
        }, 409),
      );

      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();

      expect(
        find.text('Ya tienes un reporte abierto sobre esta persona.'),
        findsOneWidget,
      );
      expect(
        _button<FilledButton>(tester, 'Enviar reporte').onPressed,
        isNotNull,
      );
    });

    testWidgets('blocks and unblocks, telling the screen below each time', (
      tester,
    ) async {
      final requests = <String>[];
      final changes = <bool>[];
      await _openDialog(tester, (request) async {
        requests.add('${request.method} ${request.url.path}');
        return jsonResponse({'message': 'ok'});
      }, onBlockChanged: changes.add);

      await tester.tap(find.text('Bloquear a $_name'));
      await tester.pumpAndSettle();
      expect(requests.last, 'POST /api/students/seller-1/block');
      expect(changes, [true]);
      expect(find.textContaining('Puedes levantar el bloqueo'), findsOneWidget);

      await tester.tap(find.text('Desbloquear a $_name'));
      await tester.pumpAndSettle();
      expect(requests.last, 'DELETE /api/students/seller-1/block');
      expect(changes, [true, false]);
      expect(find.text('Bloquear a $_name'), findsOneWidget);

      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.text('Reportar'), findsNothing);
    });

    testWidgets('a refused block changes nothing', (tester) async {
      final changes = <bool>[];
      await _openDialog(
        tester,
        (request) async => jsonResponse({'message': 'No se pudo.'}, 409),
        onBlockChanged: changes.add,
      );

      await tester.tap(find.text('Bloquear a $_name'));
      await tester.pumpAndSettle();

      expect(find.text('No se pudo.'), findsOneWidget);
      expect(find.text('Bloquear a $_name'), findsOneWidget);
      expect(changes, isEmpty);
    });
  });

  group('the conversation', () {
    testWidgets('offers to report each received message, not the own ones', (
      tester,
    ) async {
      Map? body;
      await _openConversation(
        tester,
        thread: () => conversationJson(
          messages: [
            messageJson('m1', sender: 'buyer-1', content: 'Hola'),
            messageJson('m2', sender: 'seller-1', content: 'Mensaje recibido'),
          ],
        ),
        send: (request) async {
          body = jsonDecode(request.body) as Map;
          return jsonResponse({'id': 'recepcion-3', 'status': 'open'});
        },
      );

      // Holding a message opens its options; only a received one is reported.
      await tester.longPress(find.text('Hola'));
      await tester.pumpAndSettle();
      expect(find.text('Responder'), findsOneWidget);
      expect(find.text('Reportar este mensaje'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Mensaje recibido'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reportar este mensaje'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();

      expect(body, {
        'reason': 'harassment',
        'conversationId': 'conv-1',
        'messageId': 'm2',
      });
    });

    testWidgets(
      'blocking replaces the composer and can be managed from there',
      (tester) async {
        var blocked = false;
        await _openConversation(
          tester,
          thread: () => {
            ...conversationJson(),
            'contact_closed': blocked,
            'blocked_by_me': blocked,
          },
          send: (request) async {
            blocked = request.method == 'POST';
            return jsonResponse({'message': 'ok'});
          },
        );
        expect(find.byType(TextField), findsOneWidget);
        expect(find.text(_closedByMe), findsNothing);

        await tester.tap(find.byTooltip('Reportar o bloquear'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bloquear a $_name'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cerrar'));
        await tester.pumpAndSettle();

        expect(find.text(_closedByMe), findsOneWidget);
        expect(find.byTooltip('Enviar'), findsNothing);
        expect(find.byTooltip('Grabar nota de voz'), findsNothing);

        await tester.tap(find.text('Gestionar el bloqueo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Desbloquear a $_name'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cerrar'));
        await tester.pumpAndSettle();

        expect(find.text(_closedByMe), findsNothing);
        // An empty composer offers the voice note; words turn it into send.
        expect(find.byTooltip('Grabar nota de voz'), findsOneWidget);
      },
    );

    testWidgets('a contact closed by the other side does not say who did it', (
      tester,
    ) async {
      await _openConversation(
        tester,
        thread: () => {...conversationJson(), 'contact_closed': true},
      );

      expect(find.text(_closed), findsOneWidget);
      expect(find.text('Gestionar el bloqueo'), findsNothing);
      expect(find.textContaining('Bloqueaste'), findsNothing);
      expect(find.byTooltip('Enviar'), findsNothing);
      expect(find.text('Cerrar trato'), findsNothing);
    });

    testWidgets('a closed contact stops agreeing but leaves the closure open', (
      tester,
    ) async {
      await _openConversation(
        tester,
        myId: 'seller-1',
        thread: () => {
          ...conversationJson(deal: dealJson(status: 'proposed')),
          'contact_closed': true,
        },
      );

      expect(find.textContaining(closedDealText), findsOneWidget);
      expect(_button<FilledButton>(tester, 'Aceptar').onPressed, isNull);
      expect(
        _button<OutlinedButton>(tester, 'Proponer cambios').onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.more_horiz),
            )
            .onPressed,
        isNotNull,
      );
      expect(find.textContaining('número de cobro'), findsNothing);
    });
  });

  group('the public profile', () {
    testWidgets('blocking from it updates the profile underneath', (
      tester,
    ) async {
      var blocked = false;
      await _openProfile(
        tester,
        myId: 'user-1',
        send: (request) async {
          if (request.method == 'POST') {
            blocked = true;
            return jsonResponse({'message': 'ok'});
          }
          return jsonResponse(_publicProfile(blocked: blocked));
        },
      );
      expect(find.text('Bloqueaste a $_name.'), findsNothing);

      await tester.tap(find.text('Reportar o bloquear'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bloquear a $_name'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();

      expect(find.text('Bloqueaste a $_name.'), findsOneWidget);
    });

    testWidgets('the own profile offers neither report nor block', (
      tester,
    ) async {
      await _openProfile(
        tester,
        myId: 'seller-1',
        send: (request) async => jsonResponse(_publicProfile()),
      );

      expect(find.text(_name), findsOneWidget);
      expect(find.text('Reportar o bloquear'), findsNothing);
    });
  });

  test('English keeps each sentence about a block apart', () {
    String english(String source) => translate(source, language: 'en');

    expect(
      english(_closedByMe),
      'You blocked $_name, so you can no longer write to each other. The history is still available.',
    );
    expect(
      english(
        'Bloqueaste a $_name. Puedes levantar el bloqueo cuando quieras.',
      ),
      'You blocked $_name. You can lift the block whenever you want.',
    );
    expect(english('Bloqueaste a $_name.'), 'You blocked $_name.');
    expect(english('Bloquear a $_name'), 'Block $_name');
    expect(english('Desbloquear a $_name'), 'Unblock $_name');
    expect(english('Desde el 10/19/2026'), 'Since 10/19/2026');
    expect(
      english('Encuentra Ayuda en app.upcx.tech/ayuda.'),
      'Find Help at app.upcx.tech/ayuda.',
    );
    for (final reason in personReportReasons.values) {
      expect(english(reason), isNot(reason));
    }
  });
}
