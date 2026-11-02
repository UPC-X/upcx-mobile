import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
    return jsonResponse([for (var i = 0; i < 6; i++) listingJson('$i')]);
  }
  if (path.startsWith('/api/listings/')) {
    return jsonResponse(listingJson(path.split('/').last));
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

Future<void> _openChat(WidgetTester tester) async {
  final api = UpcxApi(
    baseUrl: 'http://api.test',
    client: MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/read')) return jsonResponse({'message': 'ok'});
      if (path.endsWith('/list-1')) return jsonResponse(listingJson('list-1'));
      if (path.endsWith('/messages')) return jsonResponse([]);
      if (path.endsWith('/me/summary')) return shellResponse(request);
      return jsonResponse(conversationJson());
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
      child: MaterialApp(
        theme: buildUpcxTheme(),
        home: const ConversationScreen(id: 'conv-1'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _goToTab(WidgetTester tester, int index) async {
  tester.widget<UpcxBottomBar>(find.byType(UpcxBottomBar)).onTap(index);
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
    });

    testWidgets('the two actions of a chat share one line each', (
      tester,
    ) async {
      _usePhone(tester, _phone);
      await _openChat(tester);

      for (final label in ['Acordar encuentro', 'Gestionar cierre']) {
        expect(tester.getSize(find.text(label)).height, lessThan(24));
      }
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
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final language in ['es', 'en']) {
        final name = '${size.width}x${size.height}, text $scale, $language';

        testWidgets('access never overflows at $name', (tester) async {
          _usePhone(tester, size, scale: scale);
          await _openApp(tester, signedIn: false, language: language);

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
