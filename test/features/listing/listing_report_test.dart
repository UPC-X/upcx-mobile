import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/models/models.dart';
import 'package:upcx_mobile/core/session/saved_controller.dart';
import 'package:upcx_mobile/core/session/session_controller.dart';
import 'package:upcx_mobile/features/listing/listing_detail_screen.dart';

import '../../support/fixtures.dart';

void main() {
  testWidgets(
    'another student can report a listing and the owner sees the flag',
    (tester) async {
      Map? report;
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          if (request.method == 'POST') {
            report = jsonDecode(request.body) as Map;
            return jsonResponse({'id': 'report-1', 'status': 'open'});
          }
          final json = listingJson('listing');
          if (request.url.path.endsWith('/own')) {
            json['under_review'] = true;
            json['seller_id'] = 'user-1';
          }
          return jsonResponse(json);
        }),
      );
      final session = SessionController(api: api, tokens: MemoryTokenStore());
      session.me = Profile.fromJson(profileJson);
      session.status = SessionStatus.signedIn;
      final saved = SavedController(api);

      Future<void> pump(String id) async {
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<UpcxApi>.value(value: api),
              ChangeNotifierProvider<SessionController>.value(value: session),
              ChangeNotifierProvider<SavedController>.value(value: saved),
            ],
            child: MaterialApp(
              home: ListingDetailScreen(key: ValueKey(id), id: id),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pump('listing');
      await tester.ensureVisible(find.text('Reportar aviso'));
      await tester.tap(find.text('Reportar aviso'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Detalle (opcional)'),
        'Descripción inconsistente',
      );
      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();

      expect(report, {
        'reason': 'misleading',
        'detail': 'Descripción inconsistente',
      });
      expect(find.textContaining('report-1'), findsOneWidget);

      await pump('own');
      expect(
        find.text('Este aviso está en revisión. Sigue visible y disponible.'),
        findsOneWidget,
      );
      expect(find.text('Reportar aviso'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      saved.dispose();
      session.dispose();
      api.close();
    },
  );
}
