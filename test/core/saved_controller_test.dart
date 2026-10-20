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
}
