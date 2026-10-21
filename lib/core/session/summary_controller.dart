import 'package:flutter/foundation.dart';

import '../api/upcx_api.dart';
import '../models/notification_models.dart';

/// Exact counts from the server, independent of the pages loaded by the UI.
class SummaryController extends ChangeNotifier {
  SummaryController(this.api);

  final UpcxApi api;
  ActivitySummary value = const ActivitySummary();
  bool loaded = false;
  int _generation = 0;
  Future<void>? _pending;

  Future<void> refresh() {
    final current = _pending;
    if (current != null) return current;
    late final Future<void> pending;
    pending = _fetch().whenComplete(() {
      if (identical(_pending, pending)) _pending = null;
    });
    _pending = pending;
    return pending;
  }

  Future<void> refreshAfterChange() async {
    await _pending;
    await refresh();
  }

  Future<void> _fetch() async {
    final generation = _generation;
    try {
      final data = await api.call('/me/summary') as Map;
      if (generation != _generation) {
        return;
      }
      value = ActivitySummary.fromJson(Map<String, dynamic>.from(data));
      loaded = true;
      notifyListeners();
    } catch (_) {
      // Keep the last confirmed count until the next foreground refresh.
    }
  }

  void clear() {
    _generation++;
    _pending = null;
    value = const ActivitySummary();
    loaded = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }
}
