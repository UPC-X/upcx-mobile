import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/app.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';
import 'package:upcx_mobile/core/models/models.dart';
import 'package:upcx_mobile/core/session/session_controller.dart';
import 'package:upcx_mobile/core/session/summary_controller.dart';
import 'package:upcx_mobile/core/theme/upcx_theme.dart';
import 'package:upcx_mobile/core/widgets/upcx_segmented.dart';
import 'package:upcx_mobile/core/widgets/upcx_widgets.dart';
import 'package:upcx_mobile/features/catalog/catalog_filters_sheet.dart';
import 'package:upcx_mobile/features/chats/closure_screen.dart';
import 'package:upcx_mobile/features/chats/conversation_screen.dart';

import '../../support/chat_fixtures.dart';
import '../../support/fixtures.dart';

/// The Android phone these sizes were measured on, and a small one.
const _phone = Size(384, 832);
const _smallPhone = Size(360, 640);
const _statusBar = 34.0;
const _navigationBar = 48.0;

class _Language implements LocaleStore {
  _Language(this.value);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String language) async => value = language;
}

Future<void> _loadFont(String family, String file) async {
  final bytes = File('assets/fonts/$file').readAsBytesSync();
  await (FontLoader(
    family,
  )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

void _usePhone(WidgetTester tester, Size size, {double scale = 1}) {
  const systemBars = FakeViewPadding(top: _statusBar, bottom: _navigationBar);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1
    ..padding = systemBars
    ..viewPadding = systemBars;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

http.Response _answer(http.Request request) {
  final path = request.url.path;
  if (path == '/api/listings') {
    return jsonResponse([
      for (var i = 0; i < 6; i++)
        {
          ...listingJson('$i'),
          'seller_rating': 4.75,
          'seller_review_count': 12,
          'seller_sales_count': 20,
        },
    ]);
  }
  if (path == '/api/me/listings') {
    return jsonResponse([
      listingJson('mine'),
      {...listingJson('gone'), 'status': 'sold'},
    ]);
  }
  if (path.startsWith('/api/listings/')) {
    return jsonResponse({
      ...listingJson(path.split('/').last),
      'seller_rating': 4.75,
      'seller_review_count': 12,
      'seller_sales_count': 20,
    });
  }
  if (path.startsWith('/api/students/')) {
    return jsonResponse({
      'id': 'user-1',
      'name': 'Perfil',
      'rating': 4.5,
      'review_count': 0,
      'sales_count': 1,
      'completed_deals_count': 1,
      'rating_breakdown': {'5': 0},
      'reviews': [],
    });
  }
  return shellResponse(request);
}

Future<void> _openApp(
  WidgetTester tester, {
  bool signedIn = true,
  String language = 'es',
  void Function(http.Request request)? onRequest,
}) async {
  final tokens = MemoryTokenStore();
  if (signedIn) await tokens.write('token-sintetico');
  final api = UpcxApi(
    baseUrl: 'http://api.test',
    client: MockClient((request) async {
      onRequest?.call(request);
      return _answer(request);
    }),
  );
  final locales = LocaleController(store: _Language(language));
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    locales.dispose();
    api.close();
    currentLanguage = 'es';
  });
  await tester.pumpWidget(UpcxApp(api: api, tokens: tokens, locales: locales));
  await tester.pumpAndSettle();
}

Future<void> _openChat(
  WidgetTester tester, {
  Map<String, dynamic>? deal,
  Widget screen = const ConversationScreen(id: 'conv-1'),
}) async {
  final api = UpcxApi(
    baseUrl: 'http://api.test',
    client: MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/read')) return jsonResponse({'message': 'ok'});
      if (path.endsWith('/list-1')) return jsonResponse(listingJson('list-1'));
      if (path.endsWith('/messages')) return jsonResponse([]);
      if (path.endsWith('/me/summary')) return shellResponse(request);
      return jsonResponse(conversationJson(deal: deal));
    }),
  );
  final session = SessionController(api: api, tokens: MemoryTokenStore())
    ..me = Profile.fromJson({...profileJson, 'id': 'buyer-1'});
  final summary = SummaryController(api);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
    summary.dispose();
    api.close();
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider.value(value: api),
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider.value(value: summary),
      ],
      child: MaterialApp(theme: buildUpcxTheme(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _goToTab(WidgetTester tester, int index) async {
  tester.widget<UpcxBottomBar>(find.byType(UpcxBottomBar)).onTap(index);
  await tester.pumpAndSettle();
}

Future<void> _openMyListings(WidgetTester tester) async {
  await _goToTab(tester, 4);
  final row = find.text(translate('Mis avisos')).first;
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> _expectTargets(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

void main() {
  setUpAll(() async {
    await _loadFont('Inter', 'Inter.ttf');
    await _loadFont('PlusJakartaSans', 'PlusJakartaSans.ttf');
  });

  test('titles keep «fi» as two letters', () {
    expect(
      displayStyle().fontFeatures,
      contains(const FontFeature.disable('liga')),
    );
  });

  group('on a phone of 384 by 832', () {
    for (final route in const [
      '/notificaciones',
      '/perfil/bloqueos',
      '/perfil/editar',
      '/historial',
      '/reputacion',
      '/soporte',
      '/soporte/historial',
    ]) {
      testWidgets('$route ends above the system bar', (tester) async {
        _usePhone(tester, _phone);
        await _openApp(tester);
        unawaited(
          GoRouter.of(tester.element(find.byType(UpcxBottomBar)))
              .push<void>(route),
        );
        await tester.pumpAndSettle();

        expect(find.byType(UpcxBottomBar), findsNothing);
        expect(
          tester.getBottomLeft(find.byType(Scrollable).first).dy,
          lessThanOrEqualTo(_phone.height - _navigationBar),
        );
      });
    }

    testWidgets('access fits entirely without scrolling', (tester) async {
      _usePhone(tester, _phone);
      await _openApp(tester, signedIn: false);

      final form = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(form.position.maxScrollExtent, 0);
      expect(find.text('Tu campus.'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text('Información de uso y privacidad')).dy,
        lessThanOrEqualTo(_phone.height - _navigationBar),
      );
    });

    testWidgets('buttons speak in the font of the app', (tester) async {
      _usePhone(tester, _phone);
      await _openApp(tester, signedIn: false);

      final label = tester.widget<RichText>(
        find.descendant(
          of: find.byType(FilledButton),
          matching: find.byType(RichText),
        ),
      );
      expect(label.text.style?.fontFamily, 'Inter');
    });

    testWidgets('the catalog starts high and shows more than two rows', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      await _openApp(tester);

      final cards = find.byType(ListingCard);
      final barTop = tester.getTopLeft(find.byType(UpcxBottomBar)).dy;
      expect(tester.getTopLeft(cards.first).dy, lessThan(_phone.height * 0.3));
      expect(tester.getTopLeft(cards.at(4)).dy, lessThan(barTop));
    });

    testWidgets(
      'scrolling the catalog keeps its viewport below the status bar',
      (tester) async {
        _usePhone(tester, _phone);
        await _openApp(tester);
        final viewport = find.byType(CustomScrollView).first;
        expect(tester.getTopLeft(viewport).dy, _statusBar);

        await tester.drag(viewport, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(viewport).dy, _statusBar);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('the bar is compact and its plus keeps an accessible name', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      await _openApp(tester);
      final semantics = tester.ensureSemantics();

      final bar = tester.getSize(find.byType(UpcxBottomBar)).height;
      expect(bar - _navigationBar, lessThanOrEqualTo(62));
      expect(find.text('Publicar'), findsNothing);
      expect(find.bySemanticsLabel('Publicar'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(find.text('Publicar aviso'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the profile shows every row without scrolling', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      await _openApp(tester);
      await _goToTab(tester, 4);

      final barTop = tester.getTopLeft(find.byType(UpcxBottomBar)).dy;
      for (final label in [
        'Mis avisos',
        'Historial de compras y ventas',
        'Mi reputación',
        'Editar perfil',
        'Idioma',
        'Personas bloqueadas',
        'Soporte',
        'Información de uso y privacidad',
        'Cerrar sesión',
      ]) {
        expect(
          tester.getBottomLeft(find.text(label)).dy,
          lessThanOrEqualTo(barTop),
          reason: label,
        );
      }
    });

    testWidgets('a listing shows its photo at 3:2 and one clear action', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      await _openApp(tester);
      await tester.tap(find.byType(ListingCard).first);
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(ListingPhoto).first).height, 256);
      expect(
        tester.widget<ListingPhoto>(find.byType(ListingPhoto).first).fit,
        BoxFit.contain,
      );
      expect(find.text('Guardar aviso'), findsNothing);
      expect(find.text('Guardado'), findsNothing);
      final contact = find.text('Contactar a Ana');
      expect(tester.getSize(contact).height, lessThan(24));
      expect(
        tester
            .getSize(find.widgetWithText(FilledButton, 'Contactar a Ana'))
            .width,
        _phone.width - upcxGutter * 2,
      );
      await tester.ensureVisible(find.text('Reportar aviso'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Reportar aviso')).dx, upcxGutter);
    });

    testWidgets('the two answers to a proposal share one line', (tester) async {
      _usePhone(tester, _smallPhone);
      await _openChat(
        tester,
        deal: {
          ...dealJson(
            status: 'proposed',
            proposer: 'seller-1',
            meetingAt: DateTime.now()
                .add(const Duration(days: 1))
                .toIso8601String(),
          ),
          'buyer_accepted': false,
          'seller_accepted': true,
        },
      );

      for (final label in ['Aceptar', 'Proponer cambios']) {
        expect(tester.getSize(find.text(label)).height, lessThan(24));
      }
      expect(
        tester.getTopLeft(find.text('Aceptar')).dy,
        tester.getTopLeft(find.text('Proponer cambios')).dy,
      );
    });

    testWidgets('a new meeting after a cancelled one also takes one line', (
      tester,
    ) async {
      _usePhone(tester, _smallPhone);
      await _openChat(
        tester,
        deal: dealJson(
          status: 'cancelled',
          events: [
            eventJson('proposed'),
            eventJson('cancelled', actor: 'seller-1', reason: 'Viajo'),
          ],
        ),
      );

      expect(tester.getSize(find.text('Nuevo trato')).height, lessThan(24));
    });

    testWidgets('the no-show dialog keeps both actions on one line', (
      tester,
    ) async {
      _usePhone(tester, _smallPhone);
      await _openChat(
        tester,
        deal: dealJson(
          meetingAt: '2026-01-10T15:00:00Z',
          sellerConfirmed: false,
        ),
        screen: const ClosureScreen(conversationId: 'conv-1'),
      );
      final open = find.widgetWithText(OutlinedButton, 'Declarar inasistencia');
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      await tester.tap(open);
      await tester.pumpAndSettle();

      Finder inDialog(String label) => find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(label),
      );
      expect(
        tester.getCenter(inDialog('Volver')).dy,
        tester.getCenter(inDialog('Declarar inasistencia')).dy,
      );
    });

    testWidgets('editing and publishing again use the bar of every screen', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      await _openApp(tester);
      await _openMyListings(tester);
      final back = tester.getTopLeft(find.byTooltip('Volver'));

      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byTooltip('Volver')), back);
      expect(find.widgetWithText(AppBar, 'Editar aviso'), findsOneWidget);
      expect(find.text('Editar aviso'), findsOneWidget);
      expect(find.text('Publicar aviso'), findsNothing);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Volver a publicar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volver a publicar'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byTooltip('Volver')), back);
      expect(find.widgetWithText(AppBar, 'Volver a publicar'), findsOneWidget);
      expect(find.text('Publicar aviso'), findsNothing);
      expect(
        find.text('Revisa los datos antes de publicarlo de nuevo.'),
        findsOneWidget,
      );
    });

    testWidgets('the filter sheet takes the whole screen, over the tabs', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      await _openApp(tester);

      await tester.tap(find.byTooltip('Filtrar avisos'));
      await tester.pumpAndSettle();

      expect(find.text('Inicio').hitTestable(), findsNothing);
      expect(
        tester.getBottomLeft(find.byType(CatalogFiltersSheet)).dy,
        _phone.height,
      );
    });

    testWidgets('the filters apply what was chosen and then close', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      final campuses = <String?>[];
      await _openApp(
        tester,
        onRequest: (request) {
          if (request.url.path == '/api/listings') {
            campuses.add(request.url.queryParameters['campus']);
          }
        },
      );

      await tester.tap(find.byTooltip('Filtrar avisos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Villa'));
      await tester.pump();
      await tester.tap(find.text('Ver resultados'));
      await tester.pumpAndSettle();

      expect(find.byType(CatalogFiltersSheet), findsNothing);
      expect(campuses.last, 'Villa');
    });

    testWidgets('publishing keeps one field height and shows its currency', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      await _openApp(tester);
      await _goToTab(tester, 2);

      expect(
        tester
            .getSize(find.byType(DropdownButtonFormField<String>).first)
            .height,
        closeTo(tester.getSize(find.byType(TextField).first).height, 1),
      );
      expect(find.text('S/'), findsOneWidget);
    });

    testWidgets('editing the profile is even and its note reads in full', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      await _openApp(tester);
      await _goToTab(tester, 4);
      await tester.tap(find.text('Editar perfil'));
      await tester.pumpAndSettle();

      final campus = tester.getRect(
        find.byType(DropdownButtonFormField<String>),
      );
      final career = tester.getRect(
        find.widgetWithText(TextFormField, 'Carrera'),
      );
      expect(career.top - campus.bottom, 12);
      expect(find.textContaining('/80'), findsNothing);

      final note = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.textContaining('Es privado'),
          matching: find.byType(RichText),
        ),
      );
      expect(note.didExceedMaxLines, isFalse);
    });

    testWidgets('history uses the selector of the app and asks once per role', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      final roles = <String?>[];
      await _openApp(
        tester,
        onRequest: (request) {
          if (request.url.path == '/api/me/history') {
            roles.add(request.url.queryParameters['role']);
          }
        },
      );
      await _goToTab(tester, 4);
      await tester.tap(find.text('Historial de compras y ventas'));
      await tester.pumpAndSettle();

      expect(find.byType(UpcxSegmented), findsOneWidget);
      await tester.tap(find.text('Ventas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ventas'));
      await tester.pumpAndSettle();

      expect(roles, ['buying', 'selling']);
    });

    testWidgets('access keeps its targets of 48 and their names', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      final semantics = tester.ensureSemantics();
      await _openApp(tester, signedIn: false);

      await _expectTargets(tester);
      semantics.dispose();
    });

    testWidgets('home, profile and a listing keep their targets of 48', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      final semantics = tester.ensureSemantics();
      await _openApp(tester);

      await _expectTargets(tester);

      await _goToTab(tester, 4);
      await _expectTargets(tester);

      await _goToTab(tester, 0);
      await tester.tap(find.byType(ListingCard).first);
      await tester.pumpAndSettle();
      await _expectTargets(tester);
      semantics.dispose();
    });
  });

  for (final size in [_smallPhone, _phone]) {
    for (final language in ['es', 'en']) {
      testWidgets(
        'five actions of a listing take two rows at ${size.width}, $language',
        (tester) async {
          _usePhone(tester, size);
          await _openApp(tester, language: language);
          await _openMyListings(tester);

          double row(String label) =>
              tester.getCenter(find.text(translate(label))).dy;
          expect(row('Reservar'), row('Editar'));
          expect(row('Pausar'), row('Editar'));
          expect(row('Retirar'), row('Marcar vendido'));
          expect(row('Marcar vendido'), greaterThan(row('Editar')));
          for (final label in [
            'Editar',
            'Reservar',
            'Pausar',
            'Marcar vendido',
            'Retirar',
          ]) {
            expect(
              tester.getSize(find.text(translate(label))).height,
              lessThan(24),
              reason: label,
            );
          }
        },
      );
    }

    for (final scale in [1.0, 1.3, 2.0]) {
      for (final language in ['es', 'en']) {
        final name = '${size.width}x${size.height}, text $scale, $language';

        testWidgets('access never overflows at $name', (tester) async {
          _usePhone(tester, size, scale: scale);
          await _openApp(tester, signedIn: false, language: language);

          expect(tester.takeException(), isNull);
        });

        testWidgets('own listings never overflow at $name', (tester) async {
          _usePhone(tester, size, scale: scale);
          await _openApp(tester, language: language);
          await _openMyListings(tester);

          expect(find.text(translate('Retirar')), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('the main screens never overflow at $name', (tester) async {
          _usePhone(tester, size, scale: scale);
          await _openApp(tester, language: language);

          await tester.tap(find.byTooltip(translate('Filtrar avisos')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // However long the filters get, their actions stay within reach.
          for (final action in ['Limpiar', 'Ver resultados']) {
            expect(find.text(translate(action)).hitTestable(), findsOneWidget);
          }
          Navigator.of(tester.element(find.byType(CatalogFiltersSheet))).pop();
          await tester.pumpAndSettle();

          for (final tab in [1, 2, 3, 4, 0]) {
            await _goToTab(tester, tab);
            expect(tester.takeException(), isNull, reason: 'tab $tab');
          }

          await tester.ensureVisible(find.byType(ListingCard).first);
          await tester.pumpAndSettle();
          await tester.tap(find.byType(ListingCard).first);
          await tester.pumpAndSettle();
          expect(find.byType(PageView), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
