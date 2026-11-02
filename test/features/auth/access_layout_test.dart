import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';
import 'package:upcx_mobile/core/session/session_controller.dart';
import 'package:upcx_mobile/core/theme/upcx_theme.dart';
import 'package:upcx_mobile/core/widgets/upcx_widgets.dart';
import 'package:upcx_mobile/features/auth/access_screen.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('access stays usable with a keyboard at text scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(384, 832);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = UpcxApi(
        client: MockClient(
          (request) async => throw StateError('No request expected'),
        ),
      );
      final session = SessionController(api: api, tokens: MemoryTokenStore());
      final locales = LocaleController();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider.value(value: locales),
          ],
          child: MaterialApp(
            theme: buildUpcxTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                viewInsets: const EdgeInsets.only(bottom: 340),
              ),
              child: child!,
            ),
            home: const AccessScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'synthetic@upc.edu.pe',
      );
      await tester.ensureVisible(find.text('Enviar código'));
      await tester.pumpAndSettle();
      expect(find.text('Enviar código').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(find.text('synthetic@upc.edu.pe'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      session.dispose();
      locales.dispose();
      api.close();
    });
  }
  testWidgets('a small phone with enlarged text still reaches the form', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(384, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = UpcxApi(
      client: MockClient(
        (request) async => throw StateError('No request expected'),
      ),
    );
    final session = SessionController(api: api, tokens: MemoryTokenStore());
    final locales = LocaleController();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider.value(value: locales),
        ],
        child: MaterialApp(
          theme: buildUpcxTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const AccessScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Enviar código'));
    await tester.pumpAndSettle();
    expect(find.text('Enviar código').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    locales.dispose();
    api.close();
  });
  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('bottom navigation fits text scale $scale', (tester) async {
      tester.view.physicalSize = const Size(384, 832);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildUpcxTheme(),
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(384, 832),
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              bottomNavigationBar: UpcxBottomBar(
                currentIndex: 0,
                onTap: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Guardados').hitTestable(), findsOneWidget);
    });
  }
}
