import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/models/chat_models.dart';
import 'package:upcx_mobile/features/chats/chat_widgets.dart';
import 'package:upcx_mobile/features/chats/voice_notes.dart';

import '../../support/chat_fixtures.dart';

void main() {
  test('a trade closed on its price alone has no meeting and no no-show', () {
    final deal = Deal.fromJson({
      ...dealJson(sellerConfirmed: false),
      'meeting_point': null,
      'meeting_at': null,
    });
    expect(deal.meetingPoint, isNull);
    expect(deal.meetingAt, isNull);
    expect(deal.noShowFrom, isNull);
    expect(deal.canReportNoShow(DateTime(2099)), isFalse);
    expect(dealSummary(deal), isNot(contains('·')));
    expect(dealSummary(deal), endsWith('.00'));
  });

  test('a trade with a place and a time still reads all three', () {
    final deal = Deal.fromJson(dealJson());
    expect(dealSummary(deal).split(' · '), hasLength(3));
    expect(
      deal.noShowFrom,
      isNull,
      reason: 'a confirmation closes the no-show',
    );
  });

  test('a voice note reads its length from the thread', () {
    final message = ChatMessage.fromJson({
      ...messageJson('v1', content: ''),
      'voice_note_id': 'n1',
      'voice_duration_ms': 64200,
    });
    expect(message.hasVoice, isTrue);
    expect(message.hasPhoto, isFalse);
    expect(message.voiceDuration, const Duration(milliseconds: 64200));
    expect(voiceClock(message.voiceDuration!), '1:04');
    expect(voiceClock(Duration.zero), '0:00');
  });
}
