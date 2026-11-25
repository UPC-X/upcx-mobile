import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/analytics/analytics_controller.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';

const _granted = {
  'consent': true,
  'version': '2026-11',
  'current_version': '2026-11',
  'experiments': {'ex02_contacto': 'B'},
};
const _declined = {
  'consent': false,
  'version': '2026-11',
  'current_version': '2026-11',
  'experiments': <String, String>{},
};

void main() {
  late List<http.Request> requests;
  late Map<String, Object> state;
  late bool failEvents;

  AnalyticsController controller() {
    requests = [];
    failEvents = false;
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/me/analytics/events') {
          if (failEvents) return http.Response('{}', 503);
          return http.Response('{"accepted":1}', 200);
        }
        if (request.method == 'PUT') {
          final body = jsonDecode(request.body) as Map;
          state = body['consent'] == true ? _granted : _declined;
        }
        return http.Response(jsonEncode(state), 200);
      }),
    );
    return AnalyticsController(api, flushDelay: const Duration(hours: 1));
  }

  List<Map<String, dynamic>> sent() => [
    for (final r in requests.where(
      (r) => r.url.path == '/api/me/analytics/events',
    ))
      ...((jsonDecode(r.body) as Map)['events'] as List)
          .cast<Map<String, dynamic>>(),
  ];

  test('measures nothing and keeps condition A without consent', () async {
    state = _declined;
    final analytics = controller();
    await analytics.ensureLoaded();
    analytics.track('listing_saved', {'visit': 'v'});
    analytics.exposed(AnalyticsController.contactExperiment);
    await analytics.flush();
    expect(analytics.variant(AnalyticsController.contactExperiment), 'A');
    expect(sent(), isEmpty);
  });

  test('uses the assigned condition and reports one exposure', () async {
    state = _granted;
    final analytics = controller();
    await analytics.ensureLoaded();
    expect(analytics.variant(AnalyticsController.contactExperiment), 'B');
    analytics.exposed(AnalyticsController.contactExperiment);
    analytics.exposed(AnalyticsController.contactExperiment);
    analytics.track('search_completed', {
      'filters': 1,
      'results': 4,
      'has_query': true,
    });
    await analytics.flush();
    final events = sent();
    expect(events.map((e) => e['name']), [
      'experiment_exposed',
      'search_completed',
    ]);
    expect(events.first['properties'], {
      'experiment': 'ex02_contacto',
      'variant': 'B',
    });
    expect(events.first['id'], matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4')));
  });

  test(
    'retries a failed batch with the same ids and forgets all on leaving',
    () async {
      state = _granted;
      final analytics = controller();
      await analytics.ensureLoaded();
      analytics.track('listing_saved', {'visit': 'v'});
      failEvents = true;
      await analytics.flush();
      failEvents = false;
      await analytics.flush();
      final ids = sent().map((e) => e['id']).toList();
      expect(ids, hasLength(2));
      expect(ids.first, ids.last);

      analytics.track('listing_saved', {'visit': 'w'});
      await analytics.decide(false);
      final put = requests.lastWhere((r) => r.method == 'PUT');
      expect(jsonDecode(put.body), {'consent': false});
      expect(analytics.consent, isFalse);
      final before = sent().length;
      await analytics.flush();
      expect(sent(), hasLength(before));
    },
  );
}
