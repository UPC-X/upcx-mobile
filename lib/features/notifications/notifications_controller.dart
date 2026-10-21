import 'package:flutter/foundation.dart';

import '../../core/api/upcx_api.dart';
import '../../core/models/notification_models.dart';
import '../../core/session/summary_controller.dart';

class NotificationsController extends ChangeNotifier {
  NotificationsController(this.api, this.summary, {this.pageSize = 20});

  final UpcxApi api;
  final SummaryController summary;
  final int pageSize;
  List<ActivityNotification> items = const [];
  int total = 0;
  int _offset = 0;
  bool loading = false;
  bool loadingMore = false;
  bool marking = false;
  bool unreadOnly = false;
  String? error;
  int _generation = 0;
  bool _disposed = false;

  bool get hasMore => _offset < total;

  Future<void> load() => _fetch(reset: true);

  Future<void> loadMore() => loading || loadingMore || !hasMore
      ? Future.value()
      : _fetch(reset: false);

  Future<void> setUnreadOnly(bool value) {
    unreadOnly = value;
    return load();
  }

  Future<void> _fetch({required bool reset}) async {
    final generation = ++_generation;
    final offset = reset ? 0 : _offset;
    loading = reset;
    loadingMore = !reset;
    error = null;
    notifyListeners();
    try {
      final response = await api.send(
        '/me/notifications',
        query: {
          'limit': '$pageSize',
          'offset': '$offset',
          if (unreadOnly) 'unread': 'true',
        },
      );
      if (generation != _generation) {
        return;
      }
      final page = [
        for (final row in response.data as List)
          ActivityNotification.fromJson(Map<String, dynamic>.from(row as Map)),
      ];
      total =
          int.tryParse(response.header('X-Total-Count') ?? '') ??
          offset + page.length;
      _offset = offset + page.length;
      final byId = {
        if (!reset)
          for (final item in items) item.id: item,
        for (final item in page) item.id: item,
      };
      items = byId.values.toList();
      await summary.refresh();
    } catch (e) {
      if (generation == _generation) {
        error = userMessage(e);
      }
    } finally {
      if (generation == _generation) {
        loading = false;
        loadingMore = false;
        notifyListeners();
      }
    }
  }

  Future<String?> markRead({ActivityNotification? item}) async {
    if (marking || (item != null && !item.isUnread)) {
      return null;
    }
    marking = true;
    notifyListeners();
    try {
      await api.call(
        '/me/notifications/read',
        method: 'POST',
        body: {
          if (item != null) 'ids': [item.id],
        },
      );
      // Reload filtered pages: removing a read row changes all later offsets.
      if (unreadOnly) {
        await load();
      } else {
        final at = DateTime.now();
        items = [
          for (final row in items)
            if (item == null || item.id == row.id) row.read(at) else row,
        ];
      }
      await summary.refreshAfterChange();
      return null;
    } catch (e) {
      return userMessage(e);
    } finally {
      marking = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }
}
