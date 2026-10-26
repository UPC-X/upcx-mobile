import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/features/support/support_requests_screen.dart';

import 'dart:convert';

void main() {
  testWidgets(
    'support follows the private queue with exact total and a second page',
    (tester) async {
      final offsets = <String>[];
      final api = UpcxApi(
        client: MockClient((request) async {
          expect(request.url.path, '/api/me/support');
          offsets.add(request.url.queryParameters['offset']!);
          final offset = int.parse(offsets.last);
          return http.Response(
            jsonEncode([
              for (var i = offset; i < (offset == 0 ? 20 : 21); i++)
                {
                  'id': 'ticket-$i',
                  'subject': 'Consulta $i',
                  'body': 'Texto privado $i',
                  'status': 'reviewing',
                  'created_at': '2026-10-20T10:00:00Z',
                },
            ]),
            200,
            headers: {'X-Total-Count': '21'},
          );
        }),
      );
      await tester.pumpWidget(
        Provider.value(
          value: api,
          child: const MaterialApp(home: SupportRequestsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Cargar más'), 500);
      await tester.tap(find.text('Cargar más'));
      await tester.pumpAndSettle();
      expect(offsets, ['0', '20']);
      await tester.scrollUntilVisible(find.text('Consulta 20'), 500);
      expect(find.text('Consulta 20'), findsOneWidget);
      expect(find.text('Cargar más'), findsNothing);
    },
  );
}
