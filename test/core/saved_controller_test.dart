import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/models/models.dart';
import 'package:upcx_mobile/core/session/saved_controller.dart';

import '../support/fixtures.dart';

void main() {
  test(
    'save shows the listing at once and rolls back when the server rejects it',
    () async {
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient(
          (request) async => http.Response(
            jsonEncode({'message': 'No se pudo guardar.'}),
            500,
          ),
        ),
      );
      final saved = SavedController(api);
      final listing = Listing.fromJson(listingJson('l1'));

      final error = await saved.save(listing);

      expect(error, 'No se pudo guardar.');
      expect(saved.items, isEmpty);
      expect(saved.isSaved('l1'), isFalse);
    },
  );

  test('remove and undo keep the original position', () async {
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode([
              listingJson('l1'),
              listingJson('l2'),
              listingJson('l3'),
            ]),
            200,
          );
        }
        return http.Response('', request.method == 'DELETE' ? 204 : 200);
      }),
    );
    final saved = SavedController(api);
    await saved.load();

    final removed = saved.items[1];
    expect(await saved.remove(removed), isNull);
    expect(saved.items.map((item) => item.id), ['l1', 'l3']);

    expect(await saved.save(removed, index: 1), isNull);
    expect(saved.items.map((item) => item.id), ['l1', 'l2', 'l3']);
  });

  test(
    'a catalog favorite can be removed without downloading favorites',
    () async {
      final calls = <String>[];
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          calls.add('${request.method} ${request.url.path}');
          return http.Response('', 204);
        }),
      );
      final saved = SavedController(api);
      final listing = Listing.fromJson(
        listingJson('l1')..['is_favorite'] = true,
      );

      expect(saved.isSaved(listing.id, fallback: listing.isFavorite), isTrue);
      expect(await saved.remove(listing), isNull);
      expect(calls, ['DELETE /api/me/favorites/l1']);
      expect(saved.isSaved(listing.id, fallback: listing.isFavorite), isFalse);
      expect(saved.loaded, isFalse);
    },
  );

  test('favorites use the exact total and page offsets', () async {
    final offsets = <String?>[];
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        offsets.add(request.url.queryParameters['offset']);
        return http.Response(
          jsonEncode([listingJson('l${offsets.length}')]),
          200,
          headers: {'X-Total-Count': '130'},
        );
      }),
    );
    final saved = SavedController(api);
    await saved.load();
    expect(saved.total, 130);
    expect(saved.hasMore, isTrue);
    await saved.loadMore();
    expect(offsets, ['0', '1']);
    expect(saved.items, hasLength(2));
  });

  test('refresh keeps the open pages and survives a failure', () async {
    var status = 'available';
    var failing = false;
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        if (failing) {
          return http.Response(jsonEncode({'message': 'Sin red.'}), 500);
        }
        final offset = int.parse(request.url.queryParameters['offset']!);
        final limit = int.parse(request.url.queryParameters['limit']!);
        return http.Response(
          jsonEncode([
            for (var i = offset; i < offset + limit && i < 30; i++)
              {...listingJson('l$i'), 'status': status},
          ]),
          200,
          headers: {'X-Total-Count': '30'},
        );
      }),
    );
    final saved = SavedController(api);
    await saved.load();
    await saved.loadMore();
    expect(saved.items, hasLength(30));

    status = 'sold';
    await saved.refresh();
    expect(saved.items, hasLength(30));
    expect(saved.items.every((item) => item.isSold), isTrue);
    expect(saved.hasMore, isFalse);

    failing = true;
    status = 'available';
    await saved.refresh();
    expect(saved.items, hasLength(30));
    expect(saved.items.first.isSold, isTrue);
    expect(saved.error, isNull);
  });

  test('a listing saved during a refresh is not lost', () async {
    final release = Completer<void>();
    var reads = 0;
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        if (request.method != 'GET') return http.Response('', 200);
        if (++reads == 2) await release.future;
        return http.Response(jsonEncode([listingJson('l1')]), 200);
      }),
    );
    final saved = SavedController(api);
    await saved.load();

    final refresh = saved.refresh();
    await saved.save(Listing.fromJson(listingJson('l2')));
    release.complete();
    await refresh;

    expect(saved.items.map((item) => item.id), ['l2', 'l1']);
    expect(saved.isSaved('l2'), isTrue);
  });
}
