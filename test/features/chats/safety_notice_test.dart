import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/features/chats/chat_widgets.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';

void main() {
  tearDown(() => currentLanguage = 'es');
  testWidgets(
    'the agreement safety notice requires a busy campus and paying on receipt',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: CampusNotice())),
      );
      expect(find.textContaining('zonas concurridas'), findsOneWidget);
      expect(
        find.textContaining('paga al recibir el producto'),
        findsOneWidget,
      );
      currentLanguage = 'en';
      await tester.pumpWidget(
        const MaterialApp(
          key: ValueKey('english'),
          locale: Locale('en', 'US'),
          home: Scaffold(body: CampusNotice()),
        ),
      );
      expect(find.textContaining('busy'), findsOneWidget);
      expect(find.textContaining('zonas concurridas'), findsNothing);
    },
  );
}
