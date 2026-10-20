import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/models/chat_models.dart';

import '../support/chat_fixtures.dart';

void main() {
  test('a detail exposes both sides, messages, deal and reviews', () {
    final detail = ConversationDetail.fromJson(
      conversationJson(
        messages: [messageJson('m1', sender: 'buyer-1', content: 'Hola')],
        deal: dealJson(),
        reviews: [
          {
            'id': 'r1',
            'deal_id': 'deal-1',
            'reviewer_id': 'buyer-1',
            'rating': 5,
            'comment': 'Todo bien',
            'created_at': '2026-10-21T16:00:00Z',
          },
        ],
      ),
    );

    expect(detail.isBuyer('buyer-1'), isTrue);
    expect(detail.counterpartName('buyer-1'), 'Diego Mendoza');
    expect(detail.counterpartName('seller-1'), 'Camila Rojas');
    expect(detail.messages.single.content, 'Hola');
    expect(detail.hasReviewBy('buyer-1'), isTrue);
    expect(detail.hasReviewBy('seller-1'), isFalse);
  });

  test('a deal knows its status, confirmations and acceptances', () {
    final deal = Deal.fromJson(dealJson());

    expect(deal.isAgreed, isTrue);
    expect(deal.isOpen, isTrue);
    expect(deal.acceptedBy(buyer: true), isTrue);
    expect(deal.confirmedBy(buyer: false), isTrue);
    expect(deal.confirmedBy(buyer: true), isFalse);
    expect(Deal.fromJson(dealJson(status: 'completed')).isCompleted, isTrue);
    expect(Deal.fromJson(dealJson(status: 'cancelled')).isOpen, isFalse);
  });

  test('a conversation without a deal has no agreement', () {
    final detail = ConversationDetail.fromJson(conversationJson());

    expect(detail.deal, isNull);
    expect(detail.messages, isEmpty);
    expect(detail.reviews, isEmpty);
  });

  test('the inbox row carries the unread count and the counterpart', () {
    final summary = ConversationSummary.fromJson(summaryJson('c1', unread: 2));

    expect(summary.unreadCount, 2);
    expect(summary.lastMessage, 'Hola, ¿sigue disponible?');
    expect(summary.counterpartName('buyer-1'), 'Diego Mendoza');
    expect(summary.counterpartName('seller-1'), 'Camila Rojas');
  });

  test('payment evidence keeps the image path to fetch with the token', () {
    final evidence = PaymentEvidence.fromJson({
      'id': 'e1',
      'conversation_id': 'conv-1',
      'deal_id': 'deal-1',
      'author_id': 'buyer-1',
      'image_id': 'img-1',
      'image_url': '/api/payment-evidences/e1/image',
      'created_at': '2026-10-21T12:00:00Z',
    });

    expect(evidence.imageUrl, '/api/payment-evidences/e1/image');
    expect(evidence.authorId, 'buyer-1');
  });
}
