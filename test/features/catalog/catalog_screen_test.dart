import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/session/saved_controller.dart';
import 'package:upcx_mobile/core/session/session_controller.dart';
import 'package:upcx_mobile/core/session/summary_controller.dart';
import 'package:upcx_mobile/core/theme/upcx_theme.dart';
import 'package:upcx_mobile/features/catalog/catalog_screen.dart';

import '../../support/fixtures.dart';

void main() {
  testWidgets('empty inventory explains the state and offers a first listing', (
    tester,
  ) async {
    final api = UpcxApi(
      client: MockClient(
        (request) async =>
            jsonResponse(request.url.path.endsWith('/meta') ? metaJson : []),
      ),
    );
    final session = SessionController(api: api, tokens: MemoryTokenStore());
    final saved = SavedController(api);
    final summary = SummaryController(api);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider.value(value: api),
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider.value(value: saved),
          ChangeNotifierProvider.value(value: summary),
        ],
        child: MaterialApp(
          theme: buildUpcxTheme(),
          home: const Scaffold(body: CatalogScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Todavía no hay avisos disponibles'), findsOneWidget);
    expect(find.text('Publicar un aviso'), findsOneWidget);
    expect(
      find.text('Prueba con otra búsqueda o quita algunos filtros.'),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    saved.dispose();
    summary.dispose();
    api.close();
  });

  testWidgets(
    'clearing an empty search resets the visible query and recovers results',
    (tester) async {
      final api = UpcxApi(
        baseUrl: 'http://api.test',
        client: MockClient((request) async {
          if (request.url.path.endsWith('/meta')) return jsonResponse(metaJson);
          return jsonResponse(
            request.url.queryParameters.containsKey('q')
                ? []
                : [listingJson('visible')],
          );
        }),
      );
      final session = SessionController(api: api, tokens: MemoryTokenStore());
      final saved = SavedController(api);
      final summary = SummaryController(api);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider.value(value: api),
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider.value(value: saved),
            ChangeNotifierProvider.value(value: summary),
          ],
          child: MaterialApp(
            theme: buildUpcxTheme(),
            home: const Scaffold(body: CatalogScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'sin coincidencias');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Sin resultados'), findsOneWidget);
      await tester.tap(find.text('Limpiar filtros'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(find.text('Título visible'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      session.dispose();
      saved.dispose();
      summary.dispose();
      api.close();
    },
  );
}
