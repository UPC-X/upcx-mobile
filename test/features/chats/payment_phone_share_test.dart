import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/models/chat_models.dart';
import 'package:upcx_mobile/features/chats/conversation_controller.dart';

import '../../support/chat_fixtures.dart';
import '../../support/fixtures.dart';

void main() {
  test('only a seller explicitly shares a valid number; a lost response keeps the idempotency key', () async {
    final bodies = <Map<String, dynamic>>[];
    final api = UpcxApi(
      client: MockClient((request) async {
        bodies.add(Map<String, dynamic>.from(jsonDecode(request.body) as Map));
        if (bodies.length == 1) throw http.ClientException('lost response');
        return jsonResponse(conversationJson());
      }),
    );
    final seller = ConversationController(
      api: api,
      conversationId: 'conv-1',
      myId: 'seller-1',
    )..detail = ConversationDetail.fromJson(conversationJson());
    expect(await seller.sharePaymentPhone('+51 999 999 999'), isNotNull);
    expect(bodies, isEmpty);
    expect(await seller.sharePaymentPhone('999888777'), isNotNull);
    expect(await seller.sharePaymentPhone('999888777'), isNull);
    expect(bodies, hasLength(2));
    expect(bodies.last['content'], 'Mi número de cobro: 999888777');
    expect(bodies.last['clientId'], bodies.first['clientId']);
    final buyer = ConversationController(
      api: api,
      conversationId: 'conv-1',
      myId: 'buyer-1',
    )..detail = ConversationDetail.fromJson(conversationJson());
    expect(await buyer.sharePaymentPhone('999888777'), isNotNull);
    expect(bodies, hasLength(2));
  });
}
