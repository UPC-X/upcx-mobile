import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/session/summary_controller.dart';
import 'package:upcx_mobile/features/chats/inbox_controller.dart';

import '../../support/chat_fixtures.dart';
import '../../support/fixtures.dart';

InboxController inboxReturning(
  http.Response Function(http.Request) handler, {
  int unread = 2,
}) {
  final api = UpcxApi(
    baseUrl: 'http://api.test',
    client: MockClient(
      (request) async => request.url.path == '/api/me/summary'
          ? jsonResponse({
              'unread_notifications': 3,
              'unread_conversations': unread,
              'unread_messages': 7,
            })
          : handler(request),
    ),
  );
  return InboxController(api, summary: SummaryController(api));
}

void main() {
  test('counts the conversations with unread messages', () async {
    final inbox = inboxReturning(
      (_) => jsonResponse([
        summaryJson('c1', unread: 2),
        summaryJson('c2'),
        summaryJson('c3', unread: 1, title: 'Calculadora'),
      ]),
    );

    await inbox.load();

    expect(inbox.items, hasLength(3));
    expect(inbox.unreadConversations, 2);
  });

  test('the Todos / No leídos filter and the search narrow the rows', () async {
    final inbox = inboxReturning(
      (_) => jsonResponse([
        summaryJson('c1', unread: 2),
        summaryJson('c2'),
        summaryJson('c3', unread: 1, title: 'Calculadora'),
      ]),
    );
    await inbox.load();

    await inbox.setUnreadOnly(true);
    expect(inbox.visible.map((item) => item.id), ['c1', 'c3']);

    await inbox.setUnreadOnly(false);
    inbox.setQuery('calcu');
    expect(inbox.visible.map((item) => item.id), ['c3']);

    inbox.setQuery('mendoza');
    expect(inbox.visible.map((item) => item.id), ['c1', 'c2', 'c3']);
  });

  test('a failed load shows the API message', () async {
    final inbox = inboxReturning(
      (_) => http.Response('{"message":"Sin sesión"}', 401),
    );

    await inbox.load();

    expect(inbox.error, 'Sin sesión');
    expect(inbox.items, isEmpty);
    expect(inbox.loading, isFalse);
  });

  test('a failed refresh keeps the rows already on screen', () async {
    var offline = false;
    final inbox = inboxReturning(
      (_) => offline
          ? http.Response('', 503)
          : jsonResponse([summaryJson('c1', unread: 1)]),
      unread: 1,
    );
    await inbox.load();

    offline = true;
    await inbox.refresh();

    expect(inbox.items.single.id, 'c1');
    expect(inbox.unreadConversations, 1);
  });

  test('clear forgets the rows and the filters', () async {
    final inbox = inboxReturning(
      (_) => jsonResponse([summaryJson('c1', unread: 1)]),
    );
    await inbox.load();
    await inbox.setUnreadOnly(true);
    inbox.setQuery('algo');

    inbox.clear();

    expect(inbox.items, isEmpty);
    expect(inbox.loaded, isFalse);
    expect(inbox.unreadOnly, isFalse);
    expect(inbox.query, isEmpty);
    expect(inbox.total, 0);
  });

  test(
    'the badge uses the full summary while rows are paged and filtered',
    () async {
      final calls = <Map<String, String>>[];
      final inbox = inboxReturning((request) {
        calls.add(request.url.queryParameters);
        return http.Response(
          '[${jsonResponse(summaryJson('c1', unread: 1)).body}]',
          200,
          headers: {'X-Total-Count': '245'},
        );
      }, unread: 160);

      await inbox.load();
      expect(inbox.unreadConversations, 160);
      expect(inbox.total, 245);
      expect(inbox.hasMore, isTrue);
      await inbox.loadMore();
      expect(calls.last, {'limit': '20', 'offset': '1'});
      await inbox.setUnreadOnly(true);
      expect(calls.last, {'limit': '20', 'offset': '0', 'unread': 'true'});
      expect(inbox.unreadConversations, 160);
    },
  );
}
