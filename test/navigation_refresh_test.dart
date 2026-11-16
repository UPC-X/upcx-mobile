import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/app.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';
import 'package:upcx_mobile/core/widgets/upcx_widgets.dart';
import 'package:upcx_mobile/features/catalog/catalog_filters_sheet.dart';

import 'support/chat_fixtures.dart';
import 'support/fixtures.dart';

class _Language implements LocaleStore {
  @override
  Future<String?> read() async => 'es';
  @override
  Future<void> write(String language) async {}
}

Future<LocaleController> _open(
  WidgetTester tester,
  FutureOr<http.Response> Function(http.Request) respond,
) async {
  tester.view.physicalSize = const Size(384, 832);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = UpcxApi(
    client: MockClient(
      (request) async => request.url.path == '/api/auth/me'
          ? jsonResponse({...profileJson, 'id': 'buyer-1'})
          : respond(request),
    ),
  );
  final tokens = MemoryTokenStore();
  await tokens.write('synthetic-session');
  final locales = LocaleController(store: _Language());
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    locales.dispose();
    currentLanguage = 'es';
  });
  await tester.pumpWidget(UpcxApp(api: api, tokens: tokens, locales: locales));
  await tester.pumpAndSettle();
  return locales;
}

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(UpcxBottomBar), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'returning to a chat keeps the draft without reopening the keyboard',
    (tester) async {
      await _open(tester, (request) {
        final path = request.url.path;
        if (path == '/api/conversations') {
          return jsonResponse([summaryJson('conv-1')]);
        }
        if (path == '/api/conversations/conv-1') {
          return jsonResponse(conversationJson());
        }
        if (path.endsWith('/messages')) return jsonResponse([]);
        if (path == '/api/listings/list-1') {
          return jsonResponse(listingJson('list-1'));
        }
        return shellResponse(request);
      });
      await _tab(tester, 'Chats');
      await tester.tap(find.text('Libro de cálculo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Borrador conservado');
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(find.text('Libro de cálculo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextField, 'Borrador conservado'),
        findsOneWidget,
      );
      expect(tester.testTextInput.isVisible, isFalse);
    },
  );

  testWidgets('closing a screen or a sheet never reopens the keyboard', (
    tester,
  ) async {
    await _open(tester, (request) {
      if (request.url.path == '/api/listings') {
        return jsonResponse([listingJson('old')]);
      }
      if (request.url.path == '/api/listings/old') {
        return jsonResponse(listingJson('old'));
      }
      return shellResponse(request);
    });
    final search = find.byType(TextField);

    await tester.enterText(search, 'libro');
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(find.text('Título old'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.enterText(search, 'libro');
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(find.byTooltip('Filtrar avisos'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(CatalogFiltersSheet))).pop();
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
  });

  group('a listing read again after its chat', () {
    Future<void> openChat(
      WidgetTester tester,
      FutureOr<http.Response> Function() listing, {
      bool throughClosure = false,
    }) async {
      var reads = 0;
      await _open(tester, (request) {
        final path = request.url.path;
        if (path == '/api/listings') {
          return jsonResponse([listingJson('old')]);
        }
        if (path == '/api/listings/old') {
          return ++reads == 1 ? jsonResponse(listingJson('old')) : listing();
        }
        if (path == '/api/listings/old/contact') {
          return jsonResponse({'id': 'conv-1'});
        }
        if (path == '/api/conversations/conv-1') {
          return jsonResponse(
            conversationJson(deal: throughClosure ? dealJson() : null),
          );
        }
        if (path.endsWith('/messages')) return jsonResponse([]);
        if (path == '/api/listings/list-1') {
          return jsonResponse(listingJson('list-1'));
        }
        return shellResponse(request);
      });
      await tester.tap(find.text('Título old'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contactar a Ana'));
      await tester.pumpAndSettle();
      if (throughClosure) {
        await tester.tap(find.byTooltip('Detalle del trato'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Volver'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows that the deal sold it', (tester) async {
      await openChat(
        tester,
        () => jsonResponse({...listingJson('old'), 'status': 'sold'}),
      );
      expect(find.text('Este aviso ya fue vendido.'), findsOneWidget);
      expect(find.text('Contactar a Ana'), findsNothing);
    });

    testWidgets('also after going through the closure of the deal', (
      tester,
    ) async {
      await openChat(
        tester,
        () => jsonResponse({...listingJson('old'), 'status': 'sold'}),
        throughClosure: true,
      );
      expect(find.text('Este aviso ya fue vendido.'), findsOneWidget);
      expect(find.text('Contactar a Ana'), findsNothing);
    });

    testWidgets('even when the answer arrives once the screen is still', (
      tester,
    ) async {
      // A real network answers after the transition ended, so nothing but
      // this read can rebuild the screen.
      final answer = Completer<http.Response>();
      await openChat(tester, () => answer.future);
      expect(find.text('Contactar a Ana'), findsOneWidget);

      answer.complete(jsonResponse({...listingJson('old'), 'status': 'sold'}));
      await tester.pumpAndSettle();

      expect(find.text('Este aviso ya fue vendido.'), findsOneWidget);
      expect(find.text('Contactar a Ana'), findsNothing);
    });

    testWidgets('stays on screen when that read fails', (tester) async {
      await openChat(
        tester,
        () => jsonResponse({'message': 'Sin conexión.'}, 500),
      );
      expect(find.text('Contactar a Ana'), findsOneWidget);
      expect(find.text('No pudimos abrir el aviso'), findsNothing);
    });

    testWidgets('gives way to the error when the listing is gone', (
      tester,
    ) async {
      await openChat(
        tester,
        () => jsonResponse({'message': 'Este aviso ya no existe.'}, 404),
      );
      expect(find.text('Contactar a Ana'), findsNothing);
      expect(find.text('No pudimos abrir el aviso'), findsOneWidget);
    });
  });

  testWidgets('saved listings show their state on every visit and return', (
    tester,
  ) async {
    var status = 'available';
    await _open(tester, (request) {
      final path = request.url.path;
      if (path == '/api/me/favorites') {
        return jsonResponse([
          {...listingJson('saved'), 'status': status},
        ]);
      }
      if (path == '/api/listings/saved') {
        return jsonResponse({...listingJson('saved'), 'status': status});
      }
      return shellResponse(request);
    });
    await _tab(tester, 'Guardados');
    expect(find.text('Disponible'), findsOneWidget);

    await _tab(tester, 'Perfil');
    status = 'paused';
    await _tab(tester, 'Guardados');
    expect(find.text('Pausado'), findsOneWidget);

    await tester.tap(find.text('Título saved'));
    await tester.pumpAndSettle();
    status = 'sold';
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('Vendido'), findsOneWidget);
  });

  testWidgets(
    'tab visits reuse fresh data and pull to refresh fetches changes',
    (tester) async {
      var fresh = false;
      await _open(tester, (request) {
        if (request.url.path.endsWith('/listings')) {
          return jsonResponse([listingJson(fresh ? 'new' : 'old')]);
        }
        if (request.url.path.endsWith('/conversations')) {
          return jsonResponse([
            summaryJson(
              'conv',
              unread: fresh ? 1 : 0,
              title: fresh
                  ? 'Conversación actualizada'
                  : 'Conversación anterior',
            ),
          ]);
        }
        return shellResponse(request);
      });
      expect(find.text('Título old'), findsOneWidget);
      await _tab(tester, 'Chats');
      expect(find.text('Conversación anterior'), findsOneWidget);
      await _tab(tester, 'Perfil');
      fresh = true;
      await _tab(tester, 'Chats');
      expect(find.text('Conversación anterior'), findsOneWidget);
      unawaited(
        tester
            .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
            .show(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Conversación actualizada'), findsOneWidget);
      expect(find.text('Conversación anterior'), findsNothing);
      await _tab(tester, 'Inicio');
      expect(find.text('Título old'), findsOneWidget);
      unawaited(
        tester
            .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
            .show(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Título new'), findsOneWidget);
      expect(find.text('Título old'), findsNothing);
    },
  );

  testWidgets('returning from a detail refreshes the retained catalog', (
    tester,
  ) async {
    var fresh = false;
    await _open(tester, (request) {
      if (request.url.path == '/api/listings') {
        return jsonResponse([listingJson(fresh ? 'new' : 'old')]);
      }
      if (request.url.path == '/api/listings/old') {
        return jsonResponse(listingJson('old'));
      }
      return shellResponse(request);
    });
    await tester.tap(find.text('Título old'));
    await tester.pumpAndSettle();
    fresh = true;
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('Título new'), findsOneWidget);
    expect(find.text('Título old'), findsNothing);
  });

  testWidgets(
    'all listing photos are reachable by swipe and accessible buttons',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, (request) {
        if (request.url.path == '/api/listings') {
          return jsonResponse([listingJson('gallery')]);
        }
        if (request.url.path == '/api/listings/gallery') {
          return jsonResponse({
            ...listingJson('gallery'),
            'image_ids': ['first-photo', 'second-photo', 'third-photo'],
          });
        }
        return shellResponse(request);
      });
      await tester.tap(find.text('Título gallery'));
      await tester.pumpAndSettle();
      expect(find.text('1/3'), findsOneWidget);
      expect(tester.getCenter(find.text('1/3')).dx, 192);
      await tester.tap(find.byTooltip('Foto siguiente'));
      await tester.pumpAndSettle();
      expect(find.text('2/3'), findsOneWidget);
      expect(find.bySemanticsLabel('Foto 2 de 3'), findsOneWidget);
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text('3/3'), findsOneWidget);
      expect(tester.getCenter(find.text('3/3')).dx, 192);
      expect(find.byTooltip('Foto siguiente'), findsNothing);
      await tester.tap(find.byTooltip('Foto anterior'));
      await tester.pumpAndSettle();
      expect(find.text('2/3'), findsOneWidget);
      semantics.dispose();
    },
  );

  testWidgets('the publish accessibility label follows language changes', (
    tester,
  ) async {
    final locales = await _open(tester, shellResponse);
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('Publicar'), findsOneWidget);
    await locales.setLanguage('en');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Publish'), findsOneWidget);
    expect(find.bySemanticsLabel('Publicar'), findsNothing);
    semantics.dispose();
  });
}
