import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Disposable snapshots, stored in the OS cache (excluded from Android backup).
/// Keys include the API origin, language and a digest of the session token.
/// Messages, receipts, passwords and tokens are never written here.
class JsonCache {
  JsonCache({required this._directory});

  final Future<Directory> Function() _directory;
  Future<void> _writes = Future.value();

  /// Each combination of filters is one file. The oldest ones are the least useful.
  static const maxSnapshots = 40;

  static String digest(String value) =>
      sha256.convert(utf8.encode(value)).toString();

  Future<Directory> _root() async =>
      Directory('${(await _directory()).path}/upcx-snapshots');

  Future<Map<String, dynamic>?> read(String key) async {
    try {
      await _writes;
      final file = File('${(await _root()).path}/${digest(key)}.json');
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final saved = DateTime.parse(data['saved_at'] as String);
      if (DateTime.now().difference(saved) > const Duration(days: 7)) {
        return null;
      }
      return data['value'] as Map<String, dynamic>;
    } catch (_) {
      return null; // Eviction or corrupt snapshots must never prevent startup.
    }
  }

  Future<void> write(String key, Map<String, dynamic> value) =>
      _queue(() async {
        final root = await _root();
        await root.create(recursive: true);
        final file = File('${root.path}/${digest(key)}.json');
        final temporary = File('${file.path}.tmp');
        await temporary.writeAsString(
          jsonEncode({
            'saved_at': DateTime.now().toUtc().toIso8601String(),
            'value': value,
          }),
        );
        if (await file.exists()) await file.delete();
        await temporary.rename(file.path);
        await _prune(root);
      });

  Future<void> _prune(Directory root) async {
    final files = [
      await for (final entry in root.list())
        if (entry is File && entry.path.endsWith('.json')) entry,
    ];
    if (files.length <= maxSnapshots) return;
    final dated = [for (final file in files) (file, await file.lastModified())]
      ..sort((a, b) => a.$2.compareTo(b.$2));
    for (final (file, _) in dated.take(files.length - maxSnapshots)) {
      await file.delete();
    }
  }

  Future<void> clear() => _queue(() async {
    final root = await _root();
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<void> invalidate(Set<String> tags) => _queue(() async {
    final root = await _root();
    if (!await root.exists()) return;
    for (final entry in await root.list().toList()) {
      if (entry is! File || !entry.path.endsWith('.json')) continue;
      try {
        final document = jsonDecode(await entry.readAsString()) as Map;
        if (tags.contains((document['value'] as Map?)?['tag'])) {
          await entry.delete();
        }
      } catch (_) {
        // A damaged or concurrently evicted disposable snapshot is harmless.
      }
    }
  });

  Future<void> _queue(Future<void> Function() action) {
    _writes = _writes.then((_) => action()).catchError((Object _) {});
    return _writes;
  }
}
