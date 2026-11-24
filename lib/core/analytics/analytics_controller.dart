import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../api/upcx_api.dart';

/// Product measurement of the report (sections 8.2.8 and 8.3.1). Events go
/// only to the UPC-X API, which checks them against the plan and forwards them
/// to PostHog; nothing is queued before the student agrees to take part.
class AnalyticsController extends ChangeNotifier {
  AnalyticsController(this.api, {this.flushDelay = const Duration(seconds: 5)});

  static const contactExperiment = 'ex02_contacto';
  static const _maxBatch = 20;

  final UpcxApi api;
  final Duration flushDelay;
  bool? _consent;
  String _currentVersion = '';
  Map<String, String> _experiments = const {};
  Future<void>? _loading;
  final List<Map<String, dynamic>> _queue = [];
  final Set<String> _exposed = {};
  Timer? _timer;
  bool _disposed = false;

  /// Null until the decision is read.
  bool? get consent => _consent;

  /// Reads the decision once per session; a failure leaves the usual screens
  /// and measures nothing.
  Future<void> ensureLoaded() => _loading ??= _read().catchError((Object _) {
    _loading = null;
  });

  Future<void> _read() async {
    final data = await api.call('/me/analytics');
    _apply(Map<String, dynamic>.from(data as Map));
  }

  void _apply(Map<String, dynamic> state) {
    _consent = state['consent'] == true;
    _currentVersion = '${state['current_version'] ?? ''}';
    _experiments = {
      for (final entry in Map<String, dynamic>.from(
        state['experiments'] as Map? ?? {},
      ).entries)
        entry.key: '${entry.value}',
    };
    if (!_disposed) notifyListeners();
  }

  Future<void> decide(bool consent) async {
    final data = await api.call(
      '/me/analytics',
      method: 'PUT',
      body: consent
          ? {'consent': true, 'version': _currentVersion}
          : {'consent': false},
    );
    if (!consent) _queue.clear();
    _exposed.clear();
    _loading = Future.value();
    _apply(Map<String, dynamic>.from(data as Map));
  }

  /// Without consent every student sees the usual screen, which is condition A.
  String variant(String experiment) =>
      _consent == true ? (_experiments[experiment] ?? 'A') : 'A';

  /// The first time a participant sees the condition in this session.
  void exposed(String experiment) {
    if (_consent != true || !_exposed.add(experiment)) return;
    track('experiment_exposed', {
      'experiment': experiment,
      'variant': variant(experiment),
    });
  }

  void track(String name, [Map<String, Object> properties = const {}]) {
    if (_consent != true) return;
    _queue.add({
      'id': newEventId(),
      'name': name,
      'occurredAt': DateTime.now().toUtc().toIso8601String(),
      'properties': properties,
    });
    if (_queue.length >= _maxBatch) {
      unawaited(flush());
    } else {
      _timer ??= Timer(flushDelay, () => unawaited(flush()));
    }
  }

  /// Sends what is queued; a batch that fails is kept for the next try, with
  /// the same ids.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (_queue.isEmpty || _consent != true) return;
    final batch = _queue.take(_maxBatch).toList();
    _queue.removeRange(0, batch.length);
    try {
      await api.call(
        '/me/analytics/events',
        method: 'POST',
        body: {'events': batch},
      );
    } catch (_) {
      _queue.insertAll(0, batch);
      if (_queue.length > 100) _queue.removeRange(100, _queue.length);
      return;
    }
    if (_queue.isNotEmpty) {
      _timer ??= Timer(flushDelay, () => unawaited(flush()));
    }
  }

  /// Another student, or nobody, is signed in: forget everything.
  void clear() {
    _timer?.cancel();
    _timer = null;
    _consent = null;
    _experiments = const {};
    _loading = null;
    _queue.clear();
    _exposed.clear();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

/// The controller of the app, or null in a screen tested on its own.
AnalyticsController? analyticsOf(BuildContext context) {
  try {
    return Provider.of<AnalyticsController>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  }
}

final _random = Random.secure();

/// A random UUID (version 4) for one event, kept across retries.
String newEventId() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
