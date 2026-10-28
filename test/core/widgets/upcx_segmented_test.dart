import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';
import 'package:upcx_mobile/core/theme/upcx_theme.dart';
import 'package:upcx_mobile/core/widgets/upcx_segmented.dart';

void main() {
  for (final language in ['es', 'en']) {
    testWidgets('large publication choices remain readable in $language', (
      tester,
    ) async {
      currentLanguage = language;
      addTearDown(() => currentLanguage = 'es');
      var selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildUpcxTheme(),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 344,
                  child: UpcxSegmented(
                    labels: const ['Producto', 'Servicio', 'Tutoría'],
                    icons: const [Icons.shopping_bag, Icons.work, Icons.book],
                    selected: selected,
                    onChanged: (value) => selected = value,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in ['Producto', 'Servicio', 'Tutoría']) {
        final text = find.text(translate(label));
        final paragraph = tester.renderObject<RenderParagraph>(text);
        expect(paragraph.didExceedMaxLines, isFalse, reason: label);
        expect(text.hitTestable(), findsOneWidget);
      }
      await tester.tap(find.text(translate('Tutoría')));
      expect(selected, 2);
      expect(tester.takeException(), isNull);
    });
  }
}
