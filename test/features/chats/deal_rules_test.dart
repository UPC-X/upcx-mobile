import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/models/chat_models.dart';
import 'package:upcx_mobile/features/chats/deal_rules.dart';

import '../../support/chat_fixtures.dart';

void main() {
  test('a proposal takes a free item and prices up to two decimals', () {
    expect(parseDealPrice('0'), 0);
    expect(parseDealPrice(' 0.00 '), 0);
    expect(parseDealPrice('12,50'), 12.5);
    expect(parseDealPrice('99999999.99'), 99999999.99);
    for (final text in ['', '-1', '100000000', '12.001', '1e2', '.5', 'abc']) {
      expect(parseDealPrice(text), isNull, reason: text);
    }
  });

  test('declared receipt details are optional but must be valid', () {
    expect(amountError(''), isNull);
    expect(amountError('40,5'), isNull);
    expect(amountError('0'), isNotNull);
    expect(amountError('1.234'), isNotNull);
    expect(referenceError(''), isNull);
    expect(referenceError('A1b2'), isNull);
    for (final text in ['12345', 'A-1', 'ñ1']) {
      expect(referenceError(text), isNotNull, reason: text);
    }
  });

  test('only declared details are sent, with a dot for decimals', () {
    expect(evidenceFields(amount: '  ', reference: ' '), isEmpty);
    expect(
      evidenceFields(
        method: 'yape',
        amount: ' 40,5 ',
        reference: ' A1 ',
        replacesId: 'e1',
      ),
      {
        'method': 'yape',
        'amount': '40.5',
        'reference': 'A1',
        'replacesId': 'e1',
      },
    );
  });

  test('a receipt shows what its author declared', () {
    final declared = PaymentEvidence.fromJson(
      evidenceJson('e1', method: 'plin', amount: 22.5, reference: '7788'),
    );

    expect(declaredDetails(declared), 'Plin · S/ 22.50 · Ref. 7788');
    expect(declaredDetails(PaymentEvidence.fromJson(evidenceJson('e2'))), null);
    expect(evidenceStatusLabel('disputed'), 'Con discrepancia');
  });

  test('a closed deal says what the participants can do next', () {
    ConversationDetail thread(
      List<Map<String, dynamic>> history, {
      String listingStatus = 'available',
      bool continuous = false,
    }) => ConversationDetail.fromJson(
      conversationJson(
        deal: history.first,
        history: history,
        listingStatus: listingStatus,
        continuous: continuous,
      ),
    );
    final cancelled = dealJson(status: 'cancelled');
    final completed = dealJson(status: 'completed');

    expect(nextStepText(thread([cancelled])), contains('Quedan 2 intentos'));
    expect(
      nextStepText(thread([cancelled, cancelled])),
      contains('Queda 1 intento'),
    );
    expect(
      nextStepText(thread([cancelled, cancelled, cancelled])),
      contains('alcanzó el límite'),
    );
    expect(
      nextStepText(thread([cancelled], listingStatus: 'paused')),
      contains('no está disponible'),
    );
    expect(
      nextStepText(thread([completed], continuous: true)),
      contains('oferta es continua'),
    );
    expect(nextStepText(thread([completed], listingStatus: 'sold')), isNull);
    expect(nextStepText(thread([dealJson()])), isNull);
  });

  test('each step names who took it', () {
    final event = DealEvent.fromJson(eventJson('cancelled', actor: 'me'));

    expect(
      dealEventLabel(event, (id) => id == 'me' ? 'ti' : 'Ana'),
      'Cancelado por ti',
    );
  });

  test('an expired deal is attributed to UPC-X and says why it closed', () {
    final expired = Deal.fromJson(
      dealJson(
        status: 'cancelled',
        events: [
          {...eventJson('expired'), 'actor_id': null},
        ],
      ),
    );
    final cancelled = Deal.fromJson(
      dealJson(status: 'cancelled', events: [eventJson('cancelled')]),
    );

    expect(
      dealEventLabel(expired.events.single, (id) => 'Ana'),
      'Cancelado automáticamente por vencimiento',
    );
    expect(dealOutcome(expired), 'Venció sin confirmaciones');
    expect(expiryText(expired), contains('siete días'));
    expect(dealOutcome(cancelled), 'Cancelado');
    expect(expiryText(cancelled), isNull);
  });

  test('a closed contact says no proposals remain, whatever the listing', () {
    final closed = ConversationDetail.fromJson({
      ...conversationJson(deal: dealJson(status: 'cancelled')),
      'contact_closed': true,
    });

    expect(nextStepText(closed), 'Esta conversación ya no admite propuestas.');
  });
}
