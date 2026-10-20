import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/features/chats/conversation_controller.dart';

import '../../support/chat_fixtures.dart';
import '../../support/fixtures.dart';

void main() {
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
      var posts = 0;
      final controller = ConversationController(
        api: UpcxApi(
          baseUrl: 'http://api.test',
          client: MockClient((request) async {
            if (request.method == 'POST') {
              posts++;
              stored.add(
                messageJson('m$posts', sender: 'buyer-1', content: 'Hola'),
              );
              // The server stored the message, but its response never arrived.
              return http.Response('{"message":"Sin respuesta"}', 504);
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

      expect(posts, 1);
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
}
