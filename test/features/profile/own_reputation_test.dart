import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/features/profile/public_profile_screen.dart';

import '../../support/fixtures.dart';

void main() {
  testWidgets(
    'own reputation shows purchases plus sales and pages through received reviews',
    (tester) async {
      final offsets = <String?>[];
      final api = UpcxApi(
        client: MockClient((request) async {
          offsets.add(request.url.queryParameters['offset']);
          final second = offsets.last != null;
          return jsonResponse({
            'id': 'user-1',
            'name': 'Perfil',
            'rating': 4.5,
            'review_count': 2,
            'sales_count': 1,
            'completed_deals_count': 7,
            'rating_breakdown': {'4': 1, '5': 1},
            'reviews': [
              {
                'rating': second ? 5 : 4,
                'reviewer_name': second
                    ? 'Segundo compañero'
                    : 'Primer compañero',
                'comment': second ? 'Perfil' : 'Muy bien',
              },
            ],
          });
        }),
      );
      await tester.pumpWidget(
        Provider.value(
          value: api,
          child: const MaterialApp(
            home: PublicProfileScreen(id: 'user-1', own: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mi reputación'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('2 valoraciones positivas'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Cargar más'), 300);
      await tester.tap(find.text('Cargar más'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Segundo compañero'), 300);
      expect(offsets, [null, '1']);
      expect(find.text('Segundo compañero'), findsOneWidget);
      expect(find.text('Cargar más'), findsNothing);
    },
  );
}
