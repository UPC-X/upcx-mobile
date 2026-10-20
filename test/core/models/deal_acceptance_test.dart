import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/models/chat_models.dart';

import '../../support/chat_fixtures.dart';

Deal _deal(Map<String, dynamic> overrides) =>
    Deal.fromJson({...dealJson(status: 'proposed'), ...overrides});

void main() {
  test('the seller must accept a proposal made by the buyer', () {
    final deal = _deal({'buyer_accepted': true, 'seller_accepted': false});

    expect(deal.awaitsAcceptanceFrom(buyer: false), isTrue);
    expect(deal.awaitsAcceptanceFrom(buyer: true), isFalse);
  });

  test(
    'after a reschedule by the buyer, the buyer does not have to accept '
    'and the seller does, even though the seller is the original proposer',
    () {
      final deal = _deal({
        'proposer_id': 'seller-1',
        'buyer_accepted': true,
        'seller_accepted': false,
      });

      expect(deal.awaitsAcceptanceFrom(buyer: false), isTrue);
      expect(deal.awaitsAcceptanceFrom(buyer: true), isFalse);
    },
  );

  test('after a reschedule by the seller, the buyer must accept again', () {
    final deal = _deal({
      'proposer_id': 'buyer-1',
      'buyer_accepted': false,
      'seller_accepted': true,
    });

    expect(deal.awaitsAcceptanceFrom(buyer: true), isTrue);
    expect(deal.awaitsAcceptanceFrom(buyer: false), isFalse);
  });

  test('an agreed encounter does not ask anyone to accept', () {
    final deal = _deal({
      'status': 'agreed',
      'buyer_accepted': true,
      'seller_accepted': true,
    });

    expect(deal.awaitsAcceptanceFrom(buyer: true), isFalse);
    expect(deal.awaitsAcceptanceFrom(buyer: false), isFalse);
  });
}
