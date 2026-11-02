import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/features/chats/conversation_controller.dart';

import '../../support/chat_fixtures.dart';
import '../../support/fixtures.dart';

void main() {
  test(
    'an older evidence refresh cannot overwrite a new counterparty answer',
    () async {
      final oldResponse = Completer<http.Response>();
      var evidenceReads = 0;
      final controller = ConversationController(
        api: UpcxApi(
          client: MockClient((request) async {
            if (request.method == 'POST') {
              return jsonResponse(evidenceJson('e1', status: 'received'));
            }
            if (request.url.path.endsWith('/payment-evidences')) {
              evidenceReads++;
              if (evidenceReads == 2) return oldResponse.future;
              return jsonResponse([evidenceJson('e1')]);
            }
            return jsonResponse(conversationJson(deal: dealJson()));
          }),
        ),
        conversationId: 'conv-1',
        myId: 'seller-1',
      );
      await controller.load();
      await controller.loadEvidences();
      final pending = controller.loadEvidences();
      await Future<void>.delayed(Duration.zero);
      await controller.answerEvidence(
        controller.evidences.single,
        received: true,
      );
      oldResponse.complete(jsonResponse([evidenceJson('e1')]));
      await pending;
      expect(controller.evidences.single.isReceived, isTrue);
      controller.dispose();
    },
  );

  test('the thread is marked read once per incoming message', () async {
    final calls = <String>[];
    final controller = ConversationController(
      api: UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          calls.add('${request.method} ${request.url.path}');
          if (request.method == 'POST') {
            return jsonResponse({'message': 'Leído'});
          }
          if (request.url.path.endsWith('/messages')) return jsonResponse([]);
          return jsonResponse(conversationJson(messages: [messageJson('m1')]));
        }),
      ),
      conversationId: 'conv-1',
      myId: 'buyer-1',
    );

    await controller.load();
    await controller.refresh();

    expect(controller.detail!.messages.single.id, 'm1');
    expect(calls.where((call) => call.startsWith('POST')), hasLength(1));
  });

  test('my own messages are never marked as read', () async {
    final calls = <String>[];
    final controller = ConversationController(
      api: UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          calls.add('${request.method} ${request.url.path}');
          return jsonResponse(
            conversationJson(messages: [messageJson('m1', sender: 'buyer-1')]),
          );
        }),
      ),
      conversationId: 'conv-1',
      myId: 'buyer-1',
    );

    await controller.load();

    expect(calls.where((call) => call.startsWith('POST')), isEmpty);
  });

  test('a sent message replaces the thread with the server copy', () async {
    final controller = ConversationController(
      api: UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          if (request.url.path.endsWith('/messages')) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['content'], 'Nos vemos en la biblioteca');
            return jsonResponse(
              conversationJson(
                messages: [
                  messageJson('m1'),
                  messageJson(
                    'm2',
                    sender: 'buyer-1',
                    content: body['content'] as String,
                  ),
                ],
              ),
            );
          }
          return jsonResponse(conversationJson(messages: [messageJson('m1')]));
        }),
      ),
      conversationId: 'conv-1',
      myId: 'buyer-1',
    );
    await controller.load();

    final error = await controller.send('Nos vemos en la biblioteca');

    expect(error, isNull);
    expect(controller.detail!.messages, hasLength(2));
    expect(controller.sending, isFalse);
  });

  test('a failed send returns the message and keeps the thread', () async {
    final controller = ConversationController(
      api: UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          if (request.method == 'POST') {
            return http.Response('{"message":"Sin respuesta"}', 500);
          }
          return jsonResponse(conversationJson(messages: [messageJson('m1')]));
        }),
      ),
      conversationId: 'conv-1',
      myId: 'buyer-1',
    );
    await controller.load();

    final error = await controller.send('Hola');

    expect(error, 'Sin respuesta');
    expect(controller.detail!.messages.single.id, 'm1');
    expect(controller.sending, isFalse);
  });

  test('a deal action replaces the agreement with the response', () async {
    final controller = ConversationController(
      api: UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          if (request.url.path.endsWith('/deal/accept')) {
            return jsonResponse(
              conversationJson(deal: dealJson(status: 'agreed')),
            );
          }
          return jsonResponse(
            conversationJson(deal: dealJson(status: 'proposed')),
          );
        }),
      ),
      conversationId: 'conv-1',
      myId: 'seller-1',
    );
    await controller.load();
    expect(controller.detail!.deal!.isProposed, isTrue);

    final error = await controller.act('/deal/accept');

    expect(error, isNull);
    expect(controller.detail!.deal!.isAgreed, isTrue);
  });

  test(
    'a retry after a lost response does not store the message twice',
    () async {
      final stored = <Map<String, dynamic>>[];
      final clientIds = <String>[];
      var posts = 0;
      final controller = ConversationController(
        api: UpcxApi(
          baseUrl: 'http://api.test',
          client: MockClient((request) async {
            if (request.method == 'POST') {
              posts++;
              final clientId =
                  (jsonDecode(request.body) as Map)['clientId'] as String;
              clientIds.add(clientId);
              if (posts == 1) {
                stored.add(
                  messageJson('m1', sender: 'buyer-1', content: 'Hola')
                    ..['client_id'] = clientId,
                );
                // The server stored it, but the response never arrived.
                return http.Response('{"message":"Sin respuesta"}', 504);
              }
              return jsonResponse(conversationJson(messages: stored));
            }
            return jsonResponse(conversationJson(messages: stored));
          }),
        ),
        conversationId: 'conv-1',
        myId: 'buyer-1',
      );
      await controller.load();

      expect(await controller.send('Hola'), 'Sin respuesta');
      expect(await controller.send('Hola'), isNull);

      expect(posts, 2);
      expect(clientIds.toSet(), hasLength(1));
      expect(
        clientIds.first,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(controller.detail!.messages.map((message) => message.content), [
        'Hola',
      ]);
    },
  );

  test(
    'a retry after a failure that stored nothing sends the message',
    () async {
      final stored = <Map<String, dynamic>>[];
      var posts = 0;
      var offline = true;
      final controller = ConversationController(
        api: UpcxApi(
          baseUrl: 'http://api.test',
          client: MockClient((request) async {
            if (request.method == 'POST') {
              posts++;
              if (offline) {
                return http.Response('{"message":"Sin conexión"}', 503);
              }
              stored.add(
                messageJson('m$posts', sender: 'buyer-1', content: 'Hola'),
              );
              return jsonResponse(conversationJson(messages: stored));
            }
            return jsonResponse(conversationJson(messages: stored));
          }),
        ),
        conversationId: 'conv-1',
        myId: 'buyer-1',
      );
      await controller.load();

      expect(await controller.send('Hola'), 'Sin conexión');
      offline = false;
      expect(await controller.send('Hola'), isNull);

      expect(posts, 2);
      expect(stored, hasLength(1));
    },
  );

  test('a refused step reloads the thread to show what changed', () async {
    final calls = <String>[];
    late Map<String, dynamic> sent;
    var revision = 1;
    final controller = ConversationController(
      api: UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          calls.add('${request.method} ${request.url.path}');
          if (request.url.path.endsWith('/messages')) return jsonResponse([]);
          if (request.url.path.endsWith('/deal/accept')) {
            sent = jsonDecode(request.body) as Map<String, dynamic>;
            revision = 2;
            return jsonResponse({
              'message': 'Las condiciones cambiaron.',
              'code': 'deal.terms_changed',
            }, 409);
          }
          return jsonResponse(
            conversationJson(
              deal: dealJson(status: 'proposed', revision: revision),
            ),
          );
        }),
      ),
      conversationId: 'conv-1',
      myId: 'seller-1',
    );
    await controller.load();

    final error = await controller.act(
      '/deal/accept',
      body: {'dealId': 'deal-1', 'revision': 1},
    );

    expect(error, 'Las condiciones cambiaron.');
    expect(sent, {'dealId': 'deal-1', 'revision': 1});
    expect(controller.detail!.deal!.revision, 2);
    expect(calls, [
      'GET /api/conversations/conv-1',
      'POST /api/conversations/conv-1/deal/accept',
      'GET /api/conversations/conv-1',
      'GET /api/conversations/conv-1/messages',
    ]);
    expect(controller.acting, isFalse);
  });

  test('an access error leaves the thread as it was', () async {
    var reads = 0;
    final controller = ConversationController(
      api: UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          if (request.method == 'POST') {
            return jsonResponse({
              'message': 'No tienes acceso.',
              'code': 'access.not_yours',
            }, 403);
          }
          reads++;
          return jsonResponse(conversationJson(deal: dealJson()));
        }),
      ),
      conversationId: 'conv-1',
      myId: 'buyer-1',
    );
    await controller.load();

    expect(
      await controller.act('/deal/cancel', body: {'dealId': 'deal-1'}),
      'No tienes acceso.',
    );
    expect(reads, 1);
  });

  test('a receipt goes with its deal, the declared details and the receipt '
      'it corrects', () async {
    final folder = await Directory.systemTemp.createTemp('upcx-test');
    addTearDown(() => folder.delete(recursive: true));
    final image = File('${folder.path}/pago.png')
      ..writeAsStringSync('imagen ficticia');
    late String body;
    final controller = ConversationController(
      api: UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          final receipts = request.url.path.endsWith('/payment-evidences');
          if (receipts && request.method == 'POST') {
            body = request.body;
            return jsonResponse(
              evidenceJson('e2', method: 'yape', replacesId: 'e1'),
            );
          }
          if (receipts) {
            return jsonResponse([evidenceJson('e1', status: 'disputed')]);
          }
          return jsonResponse(conversationJson(deal: dealJson()));
        }),
      ),
      conversationId: 'conv-1',
      myId: 'buyer-1',
    );
    await controller.load();
    await controller.loadEvidences();

    final error = await controller.attachEvidence(
      image.path,
      fields: {'method': 'yape', 'replacesId': 'e1'},
    );

    expect(error, isNull);
    expect(body, contains('name="dealId"\r\n\r\ndeal-1\r\n'));
    expect(body, contains('name="method"\r\n\r\nyape\r\n'));
    expect(body, contains('name="replacesId"\r\n\r\ne1\r\n'));
    expect(controller.evidences.map((receipt) => receipt.id), ['e2', 'e1']);
    expect(controller.evidences.last.replacedBy, 'e2');
  });

  test('the other participant disputes a receipt with a note', () async {
    late String path;
    late Map<String, dynamic> sent;
    final controller = ConversationController(
      api: UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          if (request.method == 'POST') {
            path = request.url.path;
            sent = jsonDecode(request.body) as Map<String, dynamic>;
            return jsonResponse(
              evidenceJson('e1', status: 'disputed', note: 'Falta S/ 2'),
            );
          }
          if (request.url.path.endsWith('/payment-evidences')) {
            return jsonResponse([evidenceJson('e1')]);
          }
          return jsonResponse(conversationJson(deal: dealJson()));
        }),
      ),
      conversationId: 'conv-1',
      myId: 'seller-1',
    );
    await controller.load();
    await controller.loadEvidences();

    final error = await controller.answerEvidence(
      controller.evidences.single,
      received: false,
      note: '  Falta S/ 2 ',
    );

    expect(error, isNull);
    expect(path, '/api/payment-evidences/e1/disputed');
    expect(sent, {'note': 'Falta S/ 2'});
    expect(controller.evidences.single.isDisputed, isTrue);
  });

  test(
    'an answer that arrives late reloads the receipts, newest first',
    () async {
      var answered = false;
      final controller = ConversationController(
        api: UpcxApi(
          baseUrl: 'http://api.test',
          client: MockClient((request) async {
            if (request.method == 'POST') {
              answered = true;
              return jsonResponse({
                'message': 'La evidencia ya fue respondida.',
                'code': 'evidence.already_reviewed',
              }, 409);
            }
            if (request.url.path.endsWith('/payment-evidences')) {
              return jsonResponse([
                evidenceJson('e1', createdAt: '2026-10-21T12:00:00Z'),
                evidenceJson(
                  'e2',
                  status: answered ? 'received' : 'sent',
                  createdAt: '2026-10-21T12:30:00Z',
                ),
              ]);
            }
            if (request.url.path.endsWith('/messages')) return jsonResponse([]);
            return jsonResponse(conversationJson(deal: dealJson()));
          }),
        ),
        conversationId: 'conv-1',
        myId: 'seller-1',
      );
      await controller.load();
      await controller.loadEvidences();
      expect(controller.evidences.map((receipt) => receipt.id), ['e2', 'e1']);

      final error = await controller.answerEvidence(
        controller.evidences.first,
        received: true,
      );

      expect(error, 'La evidencia ya fue respondida.');
      expect(controller.evidences.first.isReceived, isTrue);
    },
  );

  test(
    'refresh preserves the thread and drains only messages after its cursor',
    () async {
      final queries = <Map<String, String>>[];
      var initial = true;
      final controller = ConversationController(
        api: UpcxApi(
          baseUrl: 'http://api.test',
          client: MockClient((request) async {
            if (request.url.path.endsWith('/read')) {
              return jsonResponse({'message': 'Leído'});
            }
            if (request.url.path.endsWith('/messages')) {
              queries.add(request.url.queryParameters);
              return jsonResponse(
                request.url.queryParameters['after'] == 'm000'
                    ? [
                        for (var i = 1; i <= 100; i++)
                          messageJson('m${i.toString().padLeft(3, '0')}'),
                      ]
                    : [messageJson('m101')],
              );
            }
            if (initial) {
              initial = false;
              return jsonResponse(
                conversationJson(messages: [messageJson('m000')]),
              );
            }
            expect(request.url.queryParameters, {'include_messages': 'false'});
            return jsonResponse(
              conversationJson(deal: dealJson(status: 'agreed')),
            );
          }),
        ),
        conversationId: 'conv-1',
        myId: 'buyer-1',
      );
      await controller.load();
      await controller.refresh();

      expect(queries, [
        {'after': 'm000', 'limit': '100'},
        {'after': 'm100', 'limit': '100'},
      ]);
      expect(controller.detail!.messages, hasLength(102));
      expect(controller.detail!.messages.first.id, 'm000');
      expect(controller.detail!.messages.last.id, 'm101');
      expect(controller.detail!.deal!.isAgreed, isTrue);
    },
  );

  group('a contact closed meanwhile', () {
    ConversationController closing(int status, String code) {
      var closed = false;
      return ConversationController(
        api: UpcxApi(
          client: MockClient((request) async {
            if (request.method == 'POST') {
              closed = code == 'contact.closed';
              return jsonResponse({
                'message': 'Rechazado.',
                'code': code,
              }, status);
            }
            if (request.url.path.endsWith('/messages')) return jsonResponse([]);
            return jsonResponse({
              ...conversationJson(),
              'contact_closed': closed,
            });
          }),
        ),
        conversationId: 'conv-1',
        myId: 'buyer-1',
      );
    }

    test('shows after a refused message', () async {
      final controller = closing(403, 'contact.closed');
      await controller.load();
      expect(controller.detail!.contactClosed, isFalse);

      expect(await controller.send('Hola'), 'Rechazado.');

      expect(controller.detail!.contactClosed, isTrue);
    });

    test('shows after a refused step of the deal', () async {
      final controller = closing(403, 'contact.closed');
      await controller.load();

      expect(await controller.act('/deal/propose', body: {}), 'Rechazado.');

      expect(controller.detail!.contactClosed, isTrue);
    });

    test('other refusals of access leave the screen as it is', () async {
      final controller = closing(403, 'terms.acceptance_required');
      await controller.load();
      final shown = controller.detail;

      expect(await controller.act('/deal/propose', body: {}), 'Rechazado.');

      expect(controller.detail, same(shown));
    });
  });
}
