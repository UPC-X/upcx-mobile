import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/models/models.dart';
import 'package:upcx_mobile/core/session/session_controller.dart';
import 'package:upcx_mobile/core/session/summary_controller.dart';
import 'package:upcx_mobile/features/chats/closure_screen.dart';
import 'package:upcx_mobile/features/chats/conversation_screen.dart';
import 'package:upcx_mobile/features/chats/trade_bar.dart';
import 'package:upcx_mobile/features/chats/deal_screen.dart';
import 'package:upcx_mobile/features/chats/evidence_screen.dart';

import '../../support/chat_fixtures.dart';
import '../../support/fixtures.dart';

/// Opens [screen] over the thread, signed in as [me], and returns every
/// request that changes something, as "METHOD /path" and its JSON body.
Future<List<List<Object?>>> _show(
  WidgetTester tester,
  Widget screen,
  Future<http.Response> Function(http.Request request) respond, {
  String me = 'buyer-1',
}) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final sent = <List<Object?>>[];
  final api = UpcxApi(
    baseUrl: 'http://api.test',
    client: MockClient((request) async {
      if (request.method != 'GET') {
        sent.add([
          '${request.method} ${request.url.path}',
          if (request.body.isNotEmpty) jsonDecode(request.body),
        ]);
      }
      if (request.url.path == '/api/meta') {
        return jsonResponse(metaJson);
      }
      if (request.url.path == '/api/me/summary') {
        return jsonResponse({
          'unread_notifications': 0,
          'unread_conversations': 0,
          'unread_messages': 0,
        });
      }
      if (request.method == 'GET' && request.url.path.endsWith('/messages')) {
        return jsonResponse([]);
      }
      return respond(request);
    }),
  );
  final session = SessionController(api: api, tokens: MemoryTokenStore())
    ..me = Profile.fromJson({...profileJson, 'id': me});
  final summary = SummaryController(api);
  final router = GoRouter(
    initialLocation: '/chats/conv-1/pantalla',
    routes: [
      GoRoute(
        path: '/chats/conv-1',
        builder: (context, state) => const Scaffold(body: Text('Hilo')),
        routes: [
          GoRoute(path: 'pantalla', builder: (context, state) => screen),
        ],
      ),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    session.dispose();
    summary.dispose();
    api.close();
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<UpcxApi>.value(value: api),
        ChangeNotifierProvider<SessionController>.value(value: session),
        ChangeNotifierProvider<SummaryController>.value(value: summary),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return sent;
}

Finder _inDialog(String text) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

String? _method(WidgetTester tester) => tester
    .widget<DropdownButton<String?>>(find.byType(DropdownButton<String?>))
    .value;

final _cancelled = dealJson(
  id: 'd2',
  status: 'cancelled',
  events: [
    eventJson('proposed', dealId: 'd2'),
    eventJson('cancelled', actor: 'seller-1', reason: 'Viajo', dealId: 'd2'),
  ],
);
final _completed = dealJson(id: 'd1', status: 'completed');

void main() {
  testWidgets('handover is sent only after an explicit confirmation', (
    tester,
  ) async {
    final sent = await _show(
      tester,
      const ClosureScreen(conversationId: 'conv-1'),
      (request) async => jsonResponse(conversationJson(deal: dealJson())),
    );
    await tester.tap(find.text('Confirmar entrega'));
    await tester.pumpAndSettle();
    expect(find.text('¿Confirmar la entrega?'), findsOneWidget);
    expect(sent, isEmpty);
    await tester.tap(_inDialog('Volver'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    await tester.tap(find.text('Confirmar entrega'));
    await tester.pumpAndSettle();
    await tester.tap(_inDialog('Confirmar entrega'));
    await tester.pumpAndSettle();
    expect(sent, [
      [
        'POST /api/conversations/conv-1/deal/confirm',
        {'dealId': 'deal-1'},
      ],
    ]);
  });

  testWidgets(
    'closeout receives the other confirmation without leaving and pauses in background',
    (tester) async {
      var completed = false;
      var reads = 0;
      await _show(tester, const ClosureScreen(conversationId: 'conv-1'), (
        request,
      ) async {
        reads++;
        return jsonResponse(
          conversationJson(
            deal: dealJson(
              status: completed ? 'completed' : 'agreed',
              buyerConfirmed: true,
              sellerConfirmed: completed,
            ),
            listingStatus: completed ? 'sold' : 'reserved',
          ),
        );
      });
      expect(find.text('Encuentro acordado'), findsOneWidget);
      completed = true;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('Entrega completada'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      final backgroundReads = reads;
      await tester.pump(const Duration(seconds: 12));
      expect(reads, backgroundReads);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(reads, greaterThan(backgroundReads));
    },
  );

  testWidgets(
    'payment evidence receives the counterparty response without losing its form draft',
    (tester) async {
      var received = false;
      await _show(tester, const EvidenceScreen(conversationId: 'conv-1'), (
        request,
      ) async {
        if (request.url.path.endsWith('/payment-evidences')) {
          return jsonResponse([
            evidenceJson('e1', status: received ? 'received' : 'sent'),
          ]);
        }
        return jsonResponse(
          conversationJson(deal: dealJson(), listingStatus: 'reserved'),
        );
      });
      expect(find.text('Pendiente de respuesta'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '18.50');
      received = true;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('Recepción confirmada'), findsOneWidget);
      expect(find.widgetWithText(TextField, '18.50'), findsOneWidget);
    },
  );

  testWidgets(
    'evidence polling clears a recovered load error and preserves the draft',
    (tester) async {
      var evidenceReads = 0;
      const loadError = 'No pudimos cargar los comprobantes.';
      await _show(tester, const EvidenceScreen(conversationId: 'conv-1'), (
        request,
      ) async {
        if (request.url.path.endsWith('/payment-evidences')) {
          if (++evidenceReads == 1) {
            return jsonResponse({'message': loadError}, 503);
          }
          return jsonResponse([evidenceJson('e1', status: 'received')]);
        }
        return jsonResponse(
          conversationJson(deal: dealJson(), listingStatus: 'reserved'),
        );
      });
      expect(find.text(loadError), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '18.50');

      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      expect(find.text('Recepción confirmada'), findsOneWidget);
      expect(find.text(loadError), findsNothing);
      expect(find.widgetWithText(TextField, '18.50'), findsOneWidget);
    },
  );

  testWidgets('evidence polling preserves a failed answer warning', (
    tester,
  ) async {
    const answerError = 'No se pudo confirmar la recepción.';
    var evidenceReads = 0;
    await _show(tester, const EvidenceScreen(conversationId: 'conv-1'), (
      request,
    ) async {
      if (request.method == 'POST') {
        return jsonResponse({'message': answerError}, 403);
      }
      if (request.url.path.endsWith('/payment-evidences')) {
        evidenceReads++;
        return jsonResponse([evidenceJson('e1')]);
      }
      return jsonResponse(
        conversationJson(deal: dealJson(), listingStatus: 'reserved'),
      );
    }, me: 'seller-1');
    await tester.tap(find.text('Confirmar recepción'));
    await tester.pumpAndSettle();
    await tester.tap(_inDialog('Confirmar recepción'));
    await tester.pumpAndSettle();
    expect(find.text(answerError), findsOneWidget);
    final readsBeforePoll = evidenceReads;

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    expect(evidenceReads, greaterThan(readsBeforePoll));
    expect(find.text(answerError), findsOneWidget);
    expect(find.text('Recepción confirmada'), findsNothing);
  });

  for (final me in ['buyer-1', 'seller-1']) {
    testWidgets('$me accepts revised terms through a single set of actions', (
      tester,
    ) async {
      final pending = {
        ...dealJson(
          status: 'proposed',
          proposer: me,
          meetingAt: DateTime.now()
              .add(const Duration(days: 1))
              .toIso8601String(),
          revision: 7,
        ),
        'buyer_accepted': me != 'buyer-1',
        'seller_accepted': me != 'seller-1',
      };
      final sent = await _show(
        tester,
        const ConversationScreen(id: 'conv-1'),
        (request) async => jsonResponse(conversationJson(deal: pending)),
        me: me,
      );

      expect(find.text('Aceptar'), findsOneWidget);
      expect(find.text('Proponer cambios'), findsOneWidget);
      expect(find.text('Cambiar propuesta'), findsNothing);
      expect(find.byTooltip('Detalle del trato'), findsOneWidget);
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      expect(sent, [
        [
          'POST /api/conversations/conv-1/deal/accept',
          {'dealId': 'deal-1', 'revision': 7},
        ],
      ]);
    });
  }

  testWidgets('the delivery is confirmed from the chat itself', (tester) async {
    final sent = await _show(
      tester,
      const ConversationScreen(id: 'conv-1'),
      (request) async =>
          jsonResponse(conversationJson(deal: dealJson(buyerConfirmed: false))),
    );

    await tester.tap(find.text('Ya se entregó'));
    await tester.pumpAndSettle();

    expect(sent.last.first, 'POST /api/conversations/conv-1/deal/confirm');
    expect(find.textContaining('número de cobro'), findsNothing);
  });

  testWidgets('an answer names the message it replies to', (tester) async {
    final sent = await _show(tester, const ConversationScreen(id: 'conv-1'), (
      request,
    ) async {
      if (request.method == 'POST') {
        return jsonResponse({
          ...messageJson('m9', sender: 'buyer-1', content: 'Sí, a las 3'),
          'reply_to_id': 'm1',
        });
      }
      return jsonResponse(
        conversationJson(
          messages: [messageJson('m1', content: '¿Puedes hoy?')],
        ),
      );
    });

    await tester.longPress(find.text('¿Puedes hoy?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Responder'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Cancelar respuesta'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Sí, a las 3');
    await tester.pump();
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();

    expect((sent.last.last as Map)['replyTo'], 'm1');
    expect(find.byTooltip('Cancelar respuesta'), findsNothing);
    // The question shows once as itself and once quoted in the answer.
    expect(find.text('¿Puedes hoy?'), findsNWidgets(2));
  });

  testWidgets('a photo message shows its picture and the photo buttons give '
      'way to the text', (tester) async {
    await _show(
      tester,
      const ConversationScreen(id: 'conv-1'),
      (request) async => jsonResponse(
        conversationJson(
          messages: [
            {...messageJson('m1', content: ''), 'image_id': 'img-1'},
          ],
        ),
      ),
    );

    final picture = tester.widget<Image>(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is NetworkImage,
      ),
    );
    expect(
      (picture.image as NetworkImage).url,
      'http://api.test/api/messages/m1/photo',
    );
    expect(find.byTooltip('Tomar una foto'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Hola');
    await tester.pump();
    expect(find.byTooltip('Tomar una foto'), findsNothing);
    expect(find.byTooltip('Elegir de la galería'), findsNothing);
  });

  test('a phone number in a message is recognised however it is spaced', () {
    expect(mentionsPhone('escríbeme al 987654321'), isTrue);
    expect(mentionsPhone('mi cel 987 654 321'), isTrue);
    expect(mentionsPhone('987-654-321 por favor'), isTrue);
    expect(mentionsPhone('cuesta 9876 soles'), isFalse);
    expect(mentionsPhone('pedido 1987654321'), isFalse);
  });

  testWidgets('the author can still edit a proposal awaiting the other party', (
    tester,
  ) async {
    await _show(
      tester,
      const ConversationScreen(id: 'conv-1'),
      (request) async =>
          jsonResponse(conversationJson(deal: dealJson(status: 'proposed'))),
    );
    expect(find.textContaining('Propuesta enviada'), findsOneWidget);
    expect(find.text('Cambiar propuesta'), findsOneWidget);
    expect(find.text('Aceptar'), findsNothing);
    expect(find.text('Proponer cambios'), findsNothing);
  });

  testWidgets('after a cancellation another meeting is proposed as a new '
      'deal', (tester) async {
    final cancelled = dealJson(id: 'd1', status: 'cancelled');
    var proposed = false;
    final sent = await _show(
      tester,
      const DealScreen(conversationId: 'conv-1'),
      (request) async {
        if (request.method == 'POST') {
          proposed = true;
        }
        final current = dealJson(
          id: 'd2',
          status: 'proposed',
          sellerConfirmed: false,
        );
        return jsonResponse(
          proposed
              ? conversationJson(deal: current, history: [current, cancelled])
              : conversationJson(deal: cancelled),
        );
      },
    );

    expect(find.text('Nuevo trato'), findsOneWidget);
    expect(find.textContaining('Quedan 2 intentos'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Biblioteca'), findsOneWidget);
    await tester.tap(find.text('Enviar propuesta'));
    await tester.pumpAndSettle();

    expect(sent.single.first, 'POST /api/conversations/conv-1/deal');
    final body = sent.single.last as Map<String, dynamic>;
    expect(body, isNot(contains('dealId')));
    expect(body, containsPair('price', 40));
    expect(body, containsPair('meetingPoint', 'Biblioteca'));
    expect(find.text('Hilo'), findsOneWidget);
  });

  testWidgets('an open proposal changes through its deal id', (tester) async {
    final sent = await _show(
      tester,
      const DealScreen(conversationId: 'conv-1'),
      (request) async => jsonResponse(
        conversationJson(
          deal: dealJson(
            status: 'proposed',
            meetingAt: '2099-01-10T15:00:00Z',
            sellerConfirmed: false,
            revision: request.method == 'PUT' ? 2 : 1,
          ),
        ),
      ),
    );

    expect(find.text('Cambiar propuesta'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '40.00'), '35,5');
    await tester.tap(find.text('Enviar cambios'));
    await tester.pumpAndSettle();

    expect(sent.single.first, 'PUT /api/conversations/conv-1/deal');
    expect(sent.single.last, containsPair('dealId', 'deal-1'));
    expect(sent.single.last, containsPair('price', 35.5));
    expect(find.text('Hilo'), findsOneWidget);
  });

  testWidgets('a listing taken while proposing locks the form', (tester) async {
    var taken = false;
    final sent = await _show(
      tester,
      const DealScreen(conversationId: 'conv-1'),
      (request) async {
        if (request.method == 'POST') {
          taken = true;
          return jsonResponse({
            'message': 'El aviso ya no está disponible.',
            'code': 'listing.unavailable',
          }, 409);
        }
        return jsonResponse(
          conversationJson(listingStatus: taken ? 'reserved' : 'available'),
        );
      },
    );

    expect(find.text('Cerrar trato'), findsOneWidget);
    // The first campus suggestion and the listing price are ready without typing.
    expect(find.widgetWithText(TextField, 'Biblioteca'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Biblioteca'))
          .selected,
      isTrue,
    );
    await tester.tap(find.text('Enviar propuesta'));
    await tester.pumpAndSettle();

    expect(sent.single.first, 'POST /api/conversations/conv-1/deal');
    expect(sent.single.last, containsPair('meetingPoint', 'Biblioteca'));
    expect(find.text('Aviso no disponible'), findsOneWidget);
    expect(find.text('Acuerdo cancelado'), findsNothing);
    expect(find.text('Enviar propuesta'), findsNothing);
  });

  testWidgets('a cancelled deal shows its reason, its steps and the earlier '
      'deals', (tester) async {
    await _show(
      tester,
      const ClosureScreen(conversationId: 'conv-1'),
      (request) async => jsonResponse(
        conversationJson(deal: _cancelled, history: [_cancelled, _completed]),
      ),
    );

    expect(find.text('Acuerdo cancelado'), findsOneWidget);
    expect(find.textContaining('Motivo: Viajo'), findsWidgets);
    expect(find.text('Pasos del acuerdo'), findsOneWidget);
    expect(find.textContaining('Cancelado por Diego Mendoza'), findsOneWidget);
    expect(find.textContaining('Propuesto por ti'), findsOneWidget);
    expect(find.text('Acuerdos anteriores'), findsOneWidget);
    expect(find.text('Reseñar esta entrega'), findsOneWidget);
    expect(find.text('Cancelar acuerdo'), findsNothing);
  });

  testWidgets('an earlier purchase is reviewed with stars only', (
    tester,
  ) async {
    var reviewed = false;
    final sent = await _show(
      tester,
      const ClosureScreen(conversationId: 'conv-1', dealId: 'd1'),
      (request) async {
        if (request.method == 'POST') {
          reviewed = true;
        }
        final earlier = dealJson(
          id: 'd1',
          status: 'completed',
          reviews: [if (reviewed) reviewJson(dealId: 'd1', comment: null)],
        );
        return jsonResponse(
          conversationJson(deal: _cancelled, history: [_cancelled, earlier]),
        );
      },
    );

    expect(find.text('Acuerdo anterior'), findsOneWidget);
    expect(find.text('Acuerdos anteriores'), findsNothing);
    await tester.tap(find.byTooltip('3 estrellas'));
    await tester.pump();
    await tester.tap(find.text('Enviar reseña'));
    await tester.pumpAndSettle();

    expect(sent, [
      [
        'POST /api/conversations/conv-1/reviews',
        {'dealId': 'd1', 'rating': 3},
      ],
    ]);
    expect(find.text('Reseña enviada'), findsOneWidget);
  });

  testWidgets('an agreed meeting nobody attended is reported as a no-show', (
    tester,
  ) async {
    var reported = false;
    final sent = await _show(
      tester,
      const ClosureScreen(conversationId: 'conv-1'),
      (request) async {
        if (request.method == 'POST') {
          reported = true;
        }
        return jsonResponse(
          conversationJson(
            deal: dealJson(
              status: reported ? 'no_show' : 'agreed',
              meetingAt: '2026-01-10T15:00:00Z',
              sellerConfirmed: false,
            ),
            listingStatus: reported ? 'available' : 'reserved',
          ),
        );
      },
    );

    await tester.tap(find.text('Declarar inasistencia'));
    await tester.pumpAndSettle();
    await tester.tap(_inDialog('Declarar inasistencia'));
    await tester.pumpAndSettle();

    expect(sent, [
      [
        'POST /api/conversations/conv-1/deal/no-show',
        {'dealId': 'deal-1'},
      ],
    ]);
    expect(find.text('Inasistencia declarada'), findsOneWidget);
  });

  testWidgets('a cancellation sends its reason; the no-show waits for the '
      'meeting', (tester) async {
    final sent = await _show(
      tester,
      const ClosureScreen(conversationId: 'conv-1'),
      (request) async => jsonResponse(
        conversationJson(
          deal: dealJson(
            meetingAt: '2099-01-10T15:00:00Z',
            sellerConfirmed: false,
          ),
          listingStatus: 'reserved',
        ),
      ),
    );

    expect(find.text('Declarar inasistencia'), findsNothing);
    expect(
      find.textContaining('podrás declarar la inasistencia desde'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancelar acuerdo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '  Viajo  ');
    await tester.tap(_inDialog('Cancelar acuerdo'));
    await tester.pumpAndSettle();

    expect(sent, [
      [
        'POST /api/conversations/conv-1/deal/cancel',
        {'dealId': 'deal-1', 'reason': 'Viajo'},
      ],
    ]);
  });

  testWidgets('the seller disputes a receipt with a note', (tester) async {
    final sent = await _show(
      tester,
      const EvidenceScreen(conversationId: 'conv-1'),
      (request) async {
        if (request.method == 'POST') {
          return jsonResponse(
            evidenceJson('e1', status: 'disputed', note: 'Falta S/ 2'),
          );
        }
        if (request.url.path.endsWith('/payment-evidences')) {
          return jsonResponse([
            evidenceJson('e1', method: 'yape', amount: 22.5, reference: '7788'),
          ]);
        }
        return jsonResponse(
          conversationJson(deal: dealJson(), listingStatus: 'reserved'),
        );
      },
      me: 'seller-1',
    );

    expect(find.text('Pendiente de respuesta'), findsOneWidget);
    expect(find.text('Yape · S/ 22.50 · Ref. 7788'), findsOneWidget);
    expect(find.text('Seleccionar imagen'), findsOneWidget);
    await tester.tap(find.text('Reportar discrepancia'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Falta S/ 2');
    await tester.tap(_inDialog('Reportar discrepancia'));
    await tester.pumpAndSettle();

    expect(sent, [
      [
        'POST /api/payment-evidences/e1/disputed',
        {'note': 'Falta S/ 2'},
      ],
    ]);
    expect(find.text('Con discrepancia'), findsOneWidget);
    expect(find.text('Nota: Falta S/ 2'), findsOneWidget);
    expect(find.text('Confirmar recepción'), findsNothing);
  });

  testWidgets('the buyer corrects a disputed receipt starting from what it '
      'declared', (tester) async {
    await _show(tester, const EvidenceScreen(conversationId: 'conv-1'), (
      request,
    ) async {
      if (request.url.path.endsWith('/payment-evidences')) {
        return jsonResponse([
          evidenceJson(
            'e1',
            status: 'disputed',
            method: 'yape',
            amount: 22.5,
            reference: '7788',
          ),
        ]);
      }
      return jsonResponse(
        conversationJson(deal: dealJson(), listingStatus: 'reserved'),
      );
    });

    await tester.tap(find.text('Corregir evidencia'));
    await tester.pumpAndSettle();

    expect(find.text('Corrigiendo una evidencia'), findsOneWidget);
    expect(_method(tester), 'yape');
    expect(find.widgetWithText(TextField, '22.50'), findsOneWidget);
    expect(find.widgetWithText(TextField, '7788'), findsOneWidget);
    expect(find.text('Corregir evidencia'), findsNothing);

    await tester.tap(find.text('No corregir'));
    await tester.pumpAndSettle();
    expect(_method(tester), isNull);
    expect(find.text('Corrigiendo una evidencia'), findsNothing);
    expect(find.widgetWithText(TextField, '22.50'), findsNothing);
  });

  testWidgets('the receipts of an earlier deal are read-only', (tester) async {
    await _show(
      tester,
      const EvidenceScreen(conversationId: 'conv-1', dealId: 'd1'),
      (request) async {
        if (request.url.path.endsWith('/payment-evidences')) {
          return jsonResponse([
            evidenceJson('e1', dealId: 'd1', status: 'received'),
            evidenceJson('e2', dealId: 'd2'),
          ]);
        }
        return jsonResponse(
          conversationJson(deal: _cancelled, history: [_cancelled, _completed]),
        );
      },
    );

    expect(find.text('Acuerdo anterior'), findsOneWidget);
    expect(find.text('Solo lectura'), findsOneWidget);
    expect(find.text('Recepción confirmada'), findsOneWidget);
    expect(find.text('Pendiente de respuesta'), findsNothing);
    expect(find.text('Seleccionar imagen'), findsNothing);
  });
}
