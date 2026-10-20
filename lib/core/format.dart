String formatPrice(num value) => 'S/ ${value.toStringAsFixed(2)}';

String relativeTime(DateTime when, {DateTime? now}) {
  final elapsed = (now ?? DateTime.now()).difference(when);
  if (elapsed.inMinutes < 1) {
    return 'Hace un momento';
  }
  if (elapsed.inHours < 1) {
    return 'Hace ${elapsed.inMinutes} min';
  }
  if (elapsed.inDays < 1) {
    return 'Hace ${elapsed.inHours} h';
  }
  if (elapsed.inDays < 30) {
    return 'Hace ${elapsed.inDays} d';
  }
  return 'Hace ${elapsed.inDays ~/ 30} meses';
}

String firstName(String name) => name.trim().split(RegExp(r'\s+')).first;

String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
  return letters.isEmpty ? '?' : letters;
}
