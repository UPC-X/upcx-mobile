import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';

void main() {
  test('copy built from values also reads in English', () {
    const copies = {
      'Hola': 'Hi',
      'Hola, Ana': 'Hi, Ana',
      'Contactar a Ana': 'Contact Ana',
      '1 resultado': '1 result',
      '3 resultados': '3 results',
      '1 aviso activo': '1 active listing',
      '3 avisos': '3 listings',
      '2 notificaciones': '2 notifications',
      '4.5 · 3 reseñas': '4.5 · 3 reviews',
      'Campus del aviso: Villa': 'Listing campus: Villa',
      'Inasistencias declaradas por sus contrapartes: 2':
          'No-shows declared by their counterparts: 2',
    };
    copies.forEach((source, english) {
      expect(translate(source, language: 'en'), english);
      expect(translate(source, language: 'es'), source);
    });
  });
}
