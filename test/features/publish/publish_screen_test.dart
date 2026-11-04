import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/features/publish/publish_screen.dart';

import '../../support/fixtures.dart';

void main() {
  testWidgets('the publish header stays below Android system insets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(384, 832);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = UpcxApi(
      client: MockClient((request) async => jsonResponse(metaJson)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Provider<UpcxApi>.value(
          value: api,
          child: const MediaQuery(
            data: MediaQueryData(padding: EdgeInsets.only(top: 34, bottom: 48)),
            child: Scaffold(body: PublishScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Publicar aviso')).dy,
      greaterThanOrEqualTo(34),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    api.close();
  });

  testWidgets('the details step names the fields it still needs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async => jsonResponse(metaJson)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Provider<UpcxApi>.value(
          value: api,
          child: const Scaffold(body: PublishScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Publicar aviso'), findsOneWidget);
    expect(find.text('Paso 1 de 2'), findsOneWidget);

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    expect(find.text('Escribe un título para tu aviso.'), findsOneWidget);
    expect(find.text('Elige el campus donde se entrega.'), findsOneWidget);
    expect(find.text('Paso 2 de 2'), findsNothing);
  });

  testWidgets('retrying a failed load brings the form', (tester) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var reads = 0;
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient(
        (request) async => ++reads == 1
            ? jsonResponse({'message': 'Sin conexión.'}, 500)
            : jsonResponse(metaJson),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Provider<UpcxApi>.value(
          value: api,
          child: const Scaffold(body: PublishScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar el formulario'), findsOneWidget);

    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Continuar'), findsOneWidget);
  });
}
