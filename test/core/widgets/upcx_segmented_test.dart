import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';
import 'package:upcx_mobile/core/theme/upcx_theme.dart';
import 'package:upcx_mobile/core/widgets/upcx_segmented.dart';

void main() {
  for (final language in ['es', 'en']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'publication choices remain readable in $language at $scale',
        (tester) async {
          currentLanguage = language;
          addTearDown(() => currentLanguage = 'es');
          var selected = 0;
          await tester.pumpWidget(
            MaterialApp(
              theme: buildUpcxTheme(),
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: scale == 1 ? 700 : 344,
                      child: UpcxSegmented(
                        labels: const ['Producto', 'Servicio', 'Tutoría'],
                        icons: const [
                          Icons.shopping_bag,
                          Icons.work,
                          Icons.book,
                        ],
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
          if (scale == 1) {
            expect({
              for (final label in ['Producto', 'Servicio', 'Tutoría'])
                tester.getTopLeft(find.text(translate(label))).dy,
            }, hasLength(1));
          }
          await tester.tap(find.text(translate('Tutoría')));
          expect(selected, 2);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
