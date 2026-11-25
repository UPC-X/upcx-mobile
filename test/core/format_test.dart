import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/format.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';

void main() {
  tearDown(() => currentLanguage = 'es');
  test('English dates and times follow en_US while amounts stay in soles', () {
    currentLanguage = 'en';
    final when = DateTime(2026, 10, 26, 14, 5);
    expect(formatDate(when), '10/26/2026');
    expect(formatClock(when), '2:05 PM');
    expect(
      formatDayLabel(when.subtract(const Duration(days: 1)), now: when),
      'Yesterday',
    );
    expect(formatPrice(1234.5), 'S/ 1,234.50');
    expect(
      relativeTime(when.subtract(const Duration(minutes: 5)), now: when),
      '5 min ago',
    );
    currentLanguage = 'es';
    expect(formatDate(when), '26/10/2026');
    expect(formatClock(when), '14:05');
  });
  test('cards name the seller briefly and the campus the way students do', () {
    expect(shortName('Alma Espinoza Navarro'), 'Alma E.');
    expect(shortName('  Vitaly '), 'Vitaly');
    expect(shortName(''), '');
    expect(campusTag('San Miguel'), 'sanmi');
    expect(campusTag('San Isidro'), 'sani');
    expect(campusTag('Monterrico'), 'monte');
    expect(campusTag('Villa'), 'villa');
    expect(campusTag('Chorrillos Sur'), 'chorr');
  });

  test('formatPrice always shows the sol symbol and two decimals', () {
    expect(formatPrice(65), 'S/ 65.00');
    expect(formatPrice(12.5), 'S/ 12.50');
  });

  test('relativeTime uses coarse Spanish buckets', () {
    final now = DateTime(2026, 10, 20, 12);
    expect(
      relativeTime(now.subtract(const Duration(seconds: 20)), now: now),
      'Ahora',
    );
    expect(
      relativeTime(now.subtract(const Duration(minutes: 5)), now: now),
      'Hace 5 min',
    );
    expect(
      relativeTime(now.subtract(const Duration(hours: 3)), now: now),
      'Hace 3 h',
    );
    expect(
      relativeTime(now.subtract(const Duration(days: 4)), now: now),
      'Hace 4 d',
    );
    expect(
      relativeTime(now.subtract(const Duration(days: 31)), now: now),
      'Hace 1 mes',
    );
    expect(
      relativeTime(now.subtract(const Duration(days: 70)), now: now),
      'Hace 2 meses',
    );
  });

  test('initialsOf and firstName ignore extra spaces', () {
    expect(initialsOf('  ana   pérez  quispe '), 'AP');
    expect(initialsOf(''), '?');
    expect(firstName('  Luis  Espinoza '), 'Luis');
  });
}
