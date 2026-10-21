import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/models/models.dart';
import 'package:upcx_mobile/features/publish/listing_repository.dart';
import 'package:upcx_mobile/features/publish/publish_draft.dart';

import '../../support/fixtures.dart';

void main() {
  test(
    'own listings send status and pagination and keep the exact total',
    () async {
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          expect(request.url.path, '/api/me/listings');
          expect(request.url.queryParameters, {
            'status': 'withdrawn',
            'limit': '20',
            'offset': '40',
          });
          return http.Response(
            jsonEncode([listingJson('l1')..['status'] = 'withdrawn']),
            200,
            headers: {'X-Total-Count': '141'},
          );
        }),
      );

      final page = await ListingRepository(api)
          .mine(status: 'withdrawn', offset: 40);
      expect(page.total, 141);
      expect(page.items.single.isWithdrawn, isTrue);
    },
  );

  test(
    'republishing creates a new listing with existing ordered image ids',
    () async {
      final calls = <String>[];
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          calls.add('${request.method} ${request.url.path}');
          final body = jsonDecode(request.body) as Map;
          expect(body['imageIds'], ['cover-1', 'photo-2']);
          expect(body['title'], 'Título old');
          expect(body.containsKey('status'), isFalse);
          expect(body.containsKey('id'), isFalse);
          return jsonResponse({'id': 'new'});
        }),
      );
      final sold = Listing.fromJson(
        listingJson('old')
          ..['status'] = 'sold'
          ..['image_ids'] = ['cover-1', 'photo-2'],
      );

      final id = await ListingRepository(api)
          .save(PublishDraft.fromListing(sold));
      expect(id, 'new');
      expect(calls, ['POST /api/listings']);
      expect(sold.isSold, isTrue);
    },
  );
}
