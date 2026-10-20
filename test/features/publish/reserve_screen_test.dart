import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/models/chat_models.dart';
import 'package:upcx_mobile/features/publish/reserve_screen.dart';

import '../../support/chat_fixtures.dart';

void main() {
  test('only the conversations of the chosen listing are offered', () {
    final all = [
      ConversationSummary.fromJson(summaryJson('a')),
      ConversationSummary.fromJson(summaryJson('b')),
      ConversationSummary.fromJson(summaryJson('c')),
    ];

    final offered = conversationsOfListing(all, 'list-b');

    expect(offered.map((item) => item.id), ['b']);
  });

  test('a listing without conversations offers none', () {
    final all = [ConversationSummary.fromJson(summaryJson('a'))];

    expect(conversationsOfListing(all, 'list-z'), isEmpty);
  });
}
