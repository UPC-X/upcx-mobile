import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/models/notification_models.dart';
import 'package:upcx_mobile/core/session/summary_controller.dart';
import 'package:upcx_mobile/features/notifications/notifications_controller.dart';

import '../../support/fixtures.dart';

Map<String, dynamic> notificationJson(
  String id, {
  String kind = 'deal_cancelled',
  String? readAt,
}) => {
  'id': id,
  'kind': kind,
  'deal_id': 'deal-old',
  'conversation_id': 'conv-1',
  'actor_id': null,
  'actor_name': null,
  'listing_title': 'Libro de prueba',
  'read_at': readAt,
  'created_at': '2026-10-21T10:00:00Z',
};

Map<String, dynamic> summaryJson(int notifications) => {
  'unread_notifications': notifications,
  'unread_conversations': 305,
  'unread_messages': 600,
};

void main() {
  test('counts stay exact with one page and a null system actor', () async {
    final queries = <Map<String, String>>[];
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/summary')) {
          return jsonResponse(summaryJson(205));
        }
        queries.add(request.url.queryParameters);
        return http.Response(
          jsonEncode([notificationJson('n1')]),
          200,
          headers: {'X-Total-Count': '205'},
        );
      }),
    );
    final summary = SummaryController(api);
    final controller = NotificationsController(api, summary);

    await controller.load();
    expect(controller.total, 205);
    expect(controller.hasMore, isTrue);
    expect(summary.value.unreadNotifications, 205);
    expect(summary.value.unreadConversations, 305);
    expect(summary.value.unreadMessages, 600);
    expect(controller.items.single.actorName, isNull);
    await controller.loadMore();
    expect(queries.last, {'limit': '20', 'offset': '1'});
    // Stable IDs deduplicate a row displaced by a newly inserted notification.
    expect(controller.items, hasLength(1));
    await controller.loadMore();
    expect(queries.last['offset'], '2');
  });

  test('reading one event names only that event; read all omits ids', () async {
    final bodies = <Map>[];
    var unread = 2;
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/summary')) {
          return jsonResponse(summaryJson(unread));
        }
        if (request.method == 'POST') {
          bodies.add(jsonDecode(request.body) as Map);
          unread = bodies.length == 1 ? 1 : 0;
          return jsonResponse({'message': 'Leído'});
        }
        return jsonResponse([notificationJson('n1'), notificationJson('n2')]);
      }),
    );
    final summary = SummaryController(api);
    final controller = NotificationsController(api, summary);
    await controller.load();

    expect(await controller.markRead(item: controller.items.first), isNull);
    expect(bodies.single, {
      'ids': ['n1'],
    });
    expect(controller.items.first.isUnread, isFalse);
    expect(controller.items.last.isUnread, isTrue);
    expect(summary.value.unreadNotifications, 1);
    expect(await controller.markRead(), isNull);
    expect(bodies.last, isEmpty);
    expect(controller.items.every((item) => !item.isUnread), isTrue);
    expect(summary.value.unreadNotifications, 0);
  });

  test('reading in the unread filter restarts pagination from zero', () async {
    var read = false;
    final queries = <Map<String, String>>[];
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/summary')) {
          return jsonResponse(summaryJson(read ? 0 : 1));
        }
        if (request.method == 'POST') {
          read = true;
          return jsonResponse({'message': 'Leído'});
        }
        queries.add(request.url.queryParameters);
        return jsonResponse(read ? [] : [notificationJson('n1')]);
      }),
    );
    final controller = NotificationsController(api, SummaryController(api));
    await controller.setUnreadOnly(true);
    await controller.markRead(item: controller.items.first);
    expect(controller.items, isEmpty);
    expect(controller.total, 0);
    expect(queries.last, {'limit': '20', 'offset': '0', 'unread': 'true'});
  });

  test(
    'failed read keeps the event unread and reports the API message',
    () async {
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          if (request.url.path.endsWith('/summary')) {
            return jsonResponse(summaryJson(1));
          }
          if (request.method == 'POST') {
            return jsonResponse({'message': 'Sin conexión'}, 503);
          }
          return jsonResponse([notificationJson('n1')]);
        }),
      );
      final summary = SummaryController(api);
      final controller = NotificationsController(api, summary);
      await controller.load();
      expect(
        await controller.markRead(item: controller.items.single),
        'Sin conexión',
      );
      expect(controller.items.single.isUnread, isTrue);
      expect(summary.value.unreadNotifications, 1);
      expect(controller.marking, isFalse);
    },
  );

  test(
    'notification destinations preserve old deals and tolerate new kinds',
    () {
      for (final kind in [
        'payment_evidence_sent',
        'payment_evidence_received',
        'payment_evidence_disputed',
      ]) {
        expect(
          ActivityNotification.fromJson(notificationJson('n1', kind: kind))
              .destination,
          '/chats/conv-1/comprobante?acuerdo=deal-old',
        );
      }
      final expiry = ActivityNotification.fromJson(
        notificationJson('n1', kind: 'deal_expired'),
      );
      expect(expiry.title, 'El encuentro venció');
      expect(expiry.destination, '/chats/conv-1/cierre?acuerdo=deal-old');
      expect(
        ActivityNotification.fromJson(notificationJson('n1', kind: 'new_kind'))
            .title,
        'Nueva actividad',
      );
    },
  );

  test(
    'a response arriving after sign out cannot restore stale counters',
    () async {
      final pending = Completer<http.Response>();
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((_) => pending.future),
      );
      final summary = SummaryController(api);
      final request = summary.refresh();
      summary.clear();
      pending.complete(jsonResponse(summaryJson(200)));
      await request;
      expect(summary.value.unreadNotifications, 0);
      expect(summary.loaded, isFalse);
    },
  );
}
