import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/format.dart';

void main() {
  test('formatPrice always shows the sol symbol and two decimals', () {
    expect(formatPrice(65), 'S/ 65.00');
    expect(formatPrice(12.5), 'S/ 12.50');
  });

  test('relativeTime uses coarse Spanish buckets', () {
    final now = DateTime(2026, 10, 20, 12);
    expect(
      relativeTime(now.subtract(const Duration(seconds: 20)), now: now),
      'Hace un momento',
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
