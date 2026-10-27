import 'l10n/locale_controller.dart';

String formatPrice(num value) {
  final parts = value.toStringAsFixed(2).split('.');
  final grouped = parts[0].replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]},',
  );
  return 'S/ $grouped.${parts[1]}';
}

String countLabel(int count, String singular, String plural) =>
    '$count ${count == 1 ? singular : plural}';

String relativeTime(DateTime when, {DateTime? now}) {
  final elapsed = (now ?? DateTime.now()).difference(when);
  if (elapsed.inMinutes < 1) {
    return currentLanguage == 'en' ? 'Just now' : 'Hace un momento';
  }
  if (elapsed.inHours < 1) {
    return currentLanguage == 'en'
        ? '${elapsed.inMinutes} min ago'
        : 'Hace ${elapsed.inMinutes} min';
  }
  if (elapsed.inDays < 1) {
    return currentLanguage == 'en'
        ? '${elapsed.inHours} h ago'
        : 'Hace ${elapsed.inHours} h';
  }
  if (elapsed.inDays < 30) {
    return currentLanguage == 'en'
        ? '${elapsed.inDays} d ago'
        : 'Hace ${elapsed.inDays} d';
  }
  final months = elapsed.inDays ~/ 30;
  return currentLanguage == 'en'
      ? '$months ${months == 1 ? 'month' : 'months'} ago'
      : 'Hace ${countLabel(months, 'mes', 'meses')}';
}

/// 18/09/2026, the way Peruvian students write dates.
String formatDate(DateTime value) {
  final local = value.toLocal();
  return currentLanguage == 'en'
      ? '${_two(local.month)}/${_two(local.day)}/${local.year}'
      : '${_two(local.day)}/${_two(local.month)}/${local.year}';
}

/// 14:30, on the device clock.
String formatClock(DateTime value) {
  final local = value.toLocal();
  if (currentLanguage == 'en') {
    return '${local.hour % 12 == 0 ? 12 : local.hour % 12}:${_two(local.minute)} ${local.hour < 12 ? 'AM' : 'PM'}';
  }
  return '${_two(local.hour)}:${_two(local.minute)}';
}

/// Hoy, Ayer or a short date for the inbox timestamps.
String formatDayLabel(DateTime value, {DateTime? now}) {
  final reference = (now ?? DateTime.now()).toLocal();
  final local = value.toLocal();
  final day = DateTime(local.year, local.month, local.day);
  final today = DateTime(reference.year, reference.month, reference.day);
  final difference = today.difference(day).inDays;
  if (difference == 0) return formatClock(local);
  if (difference == 1) return currentLanguage == 'en' ? 'Yesterday' : 'Ayer';
  return formatDate(local);
}

String _two(int value) => value.toString().padLeft(2, '0');

String firstName(String name) => name.trim().split(RegExp(r'\s+')).first;

String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
  return letters.isEmpty ? '?' : letters;
}
