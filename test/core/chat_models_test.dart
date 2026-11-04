import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/models/chat_models.dart';

import '../support/chat_fixtures.dart';

ConversationDetail _thread({
  Map<String, dynamic>? deal,
  List<Map<String, dynamic>>? history,
  String listingStatus = 'available',
  bool continuous = false,
}) => ConversationDetail.fromJson(
  conversationJson(
    deal: deal,
    history: history,
    listingStatus: listingStatus,
    continuous: continuous,
  ),
);

void main() {
  test('a detail exposes both sides, messages, deal and reviews', () {
    final detail = ConversationDetail.fromJson(
      conversationJson(
        messages: [messageJson('m1', sender: 'buyer-1', content: 'Hola')],
        deal: dealJson(),
        reviews: [reviewJson()],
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
    expect(Deal.fromJson(dealJson(status: 'no_show')).isUnsuccessful, isTrue);
  });

  test('a conversation without a deal has no agreement', () {
    final detail = ConversationDetail.fromJson(conversationJson());

    expect(detail.deal, isNull);
    expect(detail.dealHistory, isEmpty);
    expect(detail.messages, isEmpty);
    expect(detail.reviews, isEmpty);
    expect(detail.canPropose, isTrue);
    expect(detail.attemptsLeft, maxUnsuccessfulDeals);
  });

  test('after a cancellation the thread takes another proposal while '
      'attempts remain', () {
    final cancelled = dealJson(id: 'd2', status: 'cancelled');
    final noShow = dealJson(id: 'd1', status: 'no_show');

    final once = _thread(deal: cancelled, history: [cancelled]);
    expect(once.canPropose, isTrue);
    expect(once.attemptsLeft, 2);

    final twice = _thread(deal: cancelled, history: [cancelled, noShow]);
    expect(twice.attemptsLeft, 1);
    expect(twice.previousDeals.map((deal) => deal.id), ['d1']);

    final third = dealJson(id: 'd3', status: 'cancelled');
    final exhausted = _thread(deal: third, history: [third, cancelled, noShow]);
    expect(exhausted.attemptsLeft, 0);
    expect(exhausted.canPropose, isFalse);
  });

  test('an open deal or a taken listing blocks a new proposal', () {
    expect(_thread(deal: dealJson(status: 'proposed')).canPropose, isFalse);
    final cancelled = dealJson(status: 'cancelled');
    expect(
      _thread(deal: cancelled, listingStatus: 'reserved').canPropose,
      isFalse,
    );
  });

  test('a delivered single item is sold, while a continuous offer takes '
      'another purchase', () {
    final completed = dealJson(status: 'completed', holdsReservation: false);

    expect(_thread(deal: completed, listingStatus: 'sold').canPropose, isFalse);
    expect(_thread(deal: completed, continuous: true).canPropose, isTrue);
  });

  test('new terms are accepted until someone confirms or the listing is '
      'taken', () {
    final proposed = dealJson(status: 'proposed', sellerConfirmed: false);
    expect(_thread(deal: proposed).canReschedule, isTrue);

    final agreed = dealJson(sellerConfirmed: false);
    expect(
      _thread(deal: agreed, listingStatus: 'reserved').canReschedule,
      isTrue,
    );
    expect(_thread(deal: dealJson()).canReschedule, isFalse);
    expect(
      _thread(deal: proposed, listingStatus: 'reserved').canReschedule,
      isFalse,
    );
  });

  test('accepting needs a meeting ahead and an available listing', () {
    final proposed = dealJson(
      status: 'proposed',
      proposer: 'buyer-1',
      meetingAt: '2026-10-21T15:30:00Z',
    );
    final before = DateTime.parse('2026-10-21T15:00:00Z');
    final after = DateTime.parse('2026-10-21T15:31:00Z');
    final thread = _thread(deal: proposed);

    expect(thread.canAccept('seller-1', before), isTrue);
    expect(thread.canAccept('buyer-1', before), isFalse);
    expect(thread.canAccept('seller-1', after), isFalse);
    expect(
      _thread(
        deal: proposed,
        listingStatus: 'paused',
      ).canAccept('seller-1', before),
      isFalse,
    );
  });

  test('receipts go to an agreed deal holding the reservation, or to a '
      'continuous offer', () {
    expect(_thread(deal: dealJson()).takesEvidence, isTrue);
    final unreserved = dealJson(holdsReservation: false);
    expect(_thread(deal: unreserved).takesEvidence, isFalse);
    expect(_thread(deal: unreserved, continuous: true).takesEvidence, isTrue);
    expect(_thread(deal: dealJson(status: 'completed')).takesEvidence, isFalse);
  });

  test('a no-show is reported from 15 minutes after an agreed meeting '
      'nobody confirmed', () {
    final deal = Deal.fromJson(
      dealJson(
        meetingAt: '2026-10-21T15:30:00Z',
        buyerConfirmed: false,
        sellerConfirmed: false,
      ),
    );
    final from = DateTime.parse('2026-10-21T15:45:00Z');

    expect(deal.noShowFrom, from.toLocal());
    expect(
      deal.canReportNoShow(from.subtract(const Duration(seconds: 1))),
      isFalse,
    );
    expect(deal.canReportNoShow(from), isTrue);
    expect(Deal.fromJson(dealJson()).noShowFrom, isNull);
    expect(Deal.fromJson(dealJson(status: 'proposed')).noShowFrom, isNull);
  });

  test('a deal keeps its steps, the reason of its cancellation and its '
      'reviews', () {
    final deal = Deal.fromJson(
      dealJson(
        status: 'cancelled',
        revision: 3,
        events: [
          eventJson('proposed'),
          eventJson('cancelled', actor: 'seller-1', reason: 'Viajo'),
        ],
        reviews: [reviewJson(comment: null)],
      ),
    );

    expect(deal.revision, 3);
    expect(deal.lastEvent('cancelled')?.reason, 'Viajo');
    expect(deal.lastEvent('no_show_reported'), isNull);
    expect(deal.reviewedBy('buyer-1'), isTrue);
    expect(deal.reviews.single.comment, isEmpty);
  });

  test('an earlier deal is found by id; an unknown id opens the current '
      'one', () {
    final current = dealJson(id: 'd2', status: 'proposed');
    final earlier = dealJson(id: 'd1', status: 'completed');
    final thread = _thread(deal: current, history: [current, earlier]);

    expect(thread.dealById('d1')?.id, 'd1');
    expect(thread.dealById('missing')?.id, 'd2');
    expect(thread.dealById(null)?.id, 'd2');
  });

  test('the inbox row carries the unread count and the counterpart', () {
    final summary = ConversationSummary.fromJson(summaryJson('c1', unread: 2));

    expect(summary.unreadCount, 2);
    expect(summary.lastMessage, 'Hola, ¿sigue disponible?');
    expect(summary.counterpartName('buyer-1'), 'Diego Mendoza');
    expect(summary.counterpartName('seller-1'), 'Camila Rojas');
  });

  test('a receipt keeps its image path, declared details and answer', () {
    final evidence = PaymentEvidence.fromJson(
      evidenceJson(
        'e1',
        status: 'disputed',
        method: 'yape',
        amount: 22.5,
        reference: '7788',
        note: 'Falta S/ 2',
        replacedBy: 'e2',
      ),
    );

    expect(evidence.imageUrl, '/api/payment-evidences/e1/image');
    expect(evidence.authorId, 'buyer-1');
    expect(evidence.dealId, 'deal-1');
    expect(evidence.isDisputed, isTrue);
    expect(evidence.amount, 22.5);
    expect(evidence.note, 'Falta S/ 2');
    expect(evidence.replacedBy, 'e2');
    expect(evidence.replacedWith('e3').replacedBy, 'e3');
    expect(PaymentEvidence.fromJson(evidenceJson('e4')).isSent, isTrue);
  });

  test('a closed contact stops every step of agreeing and keeps the flag', () {
    ConversationDetail closed(Map<String, dynamic>? deal) =>
        ConversationDetail.fromJson({
          ...conversationJson(deal: deal),
          'contact_closed': true,
          'blocked_by_me': true,
        });
    final meeting = DateTime.now().add(const Duration(days: 2));
    final proposed = dealJson(
      status: 'proposed',
      meetingAt: meeting.toUtc().toIso8601String(),
      sellerConfirmed: false,
    );

    expect(
      _thread(deal: proposed).canAccept('seller-1', DateTime.now()),
      isTrue,
    );
    expect(_thread(deal: proposed).canReschedule, isTrue);
    expect(closed(proposed).canAccept('seller-1', DateTime.now()), isFalse);
    expect(closed(proposed).canReschedule, isFalse);
    expect(_thread().canPropose, isTrue);
    expect(closed(null).canPropose, isFalse);

    final withMessages = closed(null).withMessages(const []);
    expect(withMessages.contactClosed, isTrue);
    expect(withMessages.blockedByMe, isTrue);
    expect(_thread().contactClosed, isFalse);
    expect(_thread().blockedByMe, isFalse);
  });
}
