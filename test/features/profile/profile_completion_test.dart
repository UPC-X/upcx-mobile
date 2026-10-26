import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/models/models.dart';
import 'package:upcx_mobile/features/profile/edit_profile_screen.dart';
import 'package:upcx_mobile/features/profile/history_screen.dart';

import '../../support/fixtures.dart';

void main() {
  test('legacy number can remain unchanged but new or edited payment numbers need nine digits', () {
    expect(
      paymentPhoneError('+51 999 888 777', original: '+51 999 888 777'),
      isNull,
    );
    expect(
      paymentPhoneError('+51 111 222 333', original: '+51 999 888 777'),
      isNotNull,
    );
    expect(paymentPhoneError('999888777'), isNull);
    expect(paymentPhoneError('99988877'), isNotNull);
    expect(paymentPhoneError('99988877a'), isNotNull);
    expect(validPaymentPhone('+51 999 888 777'), isFalse);
  });
  test('own reputation uses the exact server total and all review buckets', () {
    final profile = PublicProfile.fromJson({
      'id': 'a',
      'name': 'Ana',
      'rating': 4.2,
      'review_count': 3,
      'sales_count': 1,
      'completed_deals_count': 7,
      'rating_breakdown': {'1': 0, '2': 1, '3': 0, '4': 1, '5': 1},
      'reviews': [],
    });
    expect(profile.completedDealsCount, 7);
    expect(profile.positiveReviews, 2);
  });
  testWidgets(
    'changing history role asks the server and clears the other role',
    (tester) async {
      final roles = <String>[];
      final api = UpcxApi(
        client: MockClient((request) async {
          final role = request.url.queryParameters['role']!;
          roles.add(role);
          return jsonResponse([
            {
              'deal_id': 'd',
              'conversation_id': 'c',
              'title': role == 'buying' ? 'Compra propia' : 'Venta propia',
              'counterpart_name': 'Estudiante',
              'meeting_at': '2026-10-20T10:00:00Z',
              'price': 12,
            },
          ]);
        }),
      );
      await tester.pumpWidget(
        Provider.value(
          value: api,
          child: const MaterialApp(home: HistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Compra propia'), findsOneWidget);
      await tester.tap(find.text('Ventas'));
      await tester.pumpAndSettle();
      expect(roles, ['buying', 'selling']);
      expect(find.text('Compra propia'), findsNothing);
      expect(find.text('Venta propia'), findsOneWidget);
    },
  );
}
