import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/features/catalog/catalog_controller.dart';
import 'package:upcx_mobile/features/catalog/catalog_filters.dart';

import '../../support/fixtures.dart';

void main() {
  test('CatalogFilters only sends the choices that are set', () {
    expect(const CatalogFilters().toQuery(limit: 20, offset: 0), {
      'sort': 'recent',
      'limit': '20',
      'offset': '0',
    });
    expect(
      const CatalogFilters(
        query: 'mesa',
        minPrice: 5,
      ).toQuery(limit: 20, offset: 40),
      {
        'q': 'mesa',
        'min_price': '5.0',
        'sort': 'recent',
        'limit': '20',
        'offset': '40',
      },
    );
  });

  test(
    'filters become query parameters and the total comes from X-Total-Count',
    () async {
      final queries = <Map<String, String>>[];
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          queries.add(request.url.queryParameters);
          final page = [for (var i = 0; i < 20; i++) listingJson('l$i')];
          return http.Response(
            jsonEncode(page),
            200,
            headers: {'X-Total-Count': '25'},
          );
        }),
      );
      final catalog = CatalogController(api: api);

      await catalog.applyFilters(
        const CatalogFilters(
          query: 'mesa',
          campus: 'Villa',
          minPrice: 5,
          sort: 'price_asc',
        ),
      );

      expect(queries.single, {
        'q': 'mesa',
        'campus': 'Villa',
        'min_price': '5.0',
        'sort': 'price_asc',
        'limit': '20',
        'offset': '0',
      });
      expect(catalog.items, hasLength(20));
      expect(catalog.total, 25);
      expect(catalog.hasMore, isTrue);
    },
  );

  test('loadMore appends the next page and stops at the total', () async {
    var listingCalls = 0;
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        if (request.url.path == '/api/meta') {
          return http.Response(jsonEncode(metaJson), 200);
        }
        listingCalls++;
        final offset = int.parse(request.url.queryParameters['offset']!);
        final count = offset == 0 ? 20 : 5;
        final page = [
          for (var i = 0; i < count; i++) listingJson('l${offset + i}'),
        ];
        return http.Response(
          jsonEncode(page),
          200,
          headers: {'X-Total-Count': '25'},
        );
      }),
    );
    final catalog = CatalogController(api: api);

    await catalog.load();
    await catalog.loadMore();
    await catalog.loadMore();

    expect(catalog.items, hasLength(25));
    expect(catalog.hasMore, isFalse);
    expect(catalog.meta?.campuses, contains('Villa'));
    expect(listingCalls, 2);
  });

  test(
    'a failed reload clears the list and keeps the server message',
    () async {
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          if (request.url.path == '/api/meta') {
            return http.Response(jsonEncode(metaJson), 200);
          }
          return http.Response(
            jsonEncode({'message': 'Servicio temporalmente no disponible.'}),
            503,
          );
        }),
      );
      final catalog = CatalogController(api: api);

      await catalog.load();

      expect(catalog.items, isEmpty);
      expect(catalog.total, 0);
      expect(catalog.error, 'Servicio temporalmente no disponible.');
    },
  );
}
