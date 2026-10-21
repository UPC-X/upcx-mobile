import 'package:flutter/foundation.dart';

import '../../core/api/upcx_api.dart';
import '../../core/models/chat_models.dart';
import '../../core/session/summary_controller.dart';

/// The conversation list behind the Chats tab and its unread badge.
class InboxController extends ChangeNotifier {
  InboxController(this.api, {required this.summary, this.pageSize = 20});

  final UpcxApi api;
  final SummaryController summary;
  final int pageSize;
  final List<ConversationSummary> _items = [];
  bool loading = false;
  bool loaded = false;
  bool loadingMore = false;
  bool _refreshing = false;
  int total = 0;
  int _offset = 0;
  int _generation = 0;
  bool unreadOnly = false;
  String query = '';
  String? error;

  List<ConversationSummary> get items => List.unmodifiable(_items);

  /// Rows after the search text and the Todos / No leídos filter.
  List<ConversationSummary> get visible {
    final text = query.trim().toLowerCase();
    return [
      for (final item in _items)
        if ((!unreadOnly || item.unreadCount > 0) &&
            (text.isEmpty || _matches(item, text)))
          item,
    ];
  }

  int get unreadConversations => summary.value.unreadConversations;
  bool get hasMore => _offset < total;

  static bool _matches(ConversationSummary item, String text) =>
      item.title.toLowerCase().contains(text) ||
      item.sellerName.toLowerCase().contains(text) ||
      item.buyerName.toLowerCase().contains(text);

  Future<void> ensureLoaded() => loaded || loading ? Future.value() : load();

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      await _fetch(reset: true);
    } catch (e) {
      error = userMessage(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Quiet refresh: a failed attempt keeps the rows already on screen.
  Future<void> refresh() async {
    if (loading || loadingMore || _refreshing) return;
    _refreshing = true;
    try {
      await _fetch(reset: true);
      error = null;
    } catch (_) {
      // The previous list stays visible until the next attempt.
    } finally {
      _refreshing = false;
    }
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (loading || loadingMore || _refreshing || !hasMore) return;
    loadingMore = true;
    notifyListeners();
    try {
      await _fetch(reset: false);
      error = null;
    } catch (e) {
      error = userMessage(e);
    } finally {
      loadingMore = false;
      notifyListeners();
    }
  }

  Future<void> _fetch({required bool reset}) async {
    final generation = ++_generation;
    final offset = reset ? 0 : _offset;
    final response = await api.send(
      '/conversations',
      query: {
        'limit': '$pageSize',
        'offset': '$offset',
        if (unreadOnly) 'unread': 'true',
      },
    );
    if (generation != _generation) return;
    final rows = [
      for (final item in response.data as List)
        ConversationSummary.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
    total =
        int.tryParse(response.header('X-Total-Count') ?? '') ??
        offset + rows.length;
    _offset = offset + rows.length;
    if (reset) _items.clear();
    for (final row in rows) {
      if (!_items.any((item) => item.id == row.id)) _items.add(row);
    }
    loaded = true;
    await summary.refresh();
  }

  Future<void> setUnreadOnly(bool value) {
    unreadOnly = value;
    return load();
  }

  void setQuery(String value) {
    query = value;
    notifyListeners();
  }

  void clear() {
    _items.clear();
    _generation++;
    total = 0;
    _offset = 0;
    loadingMore = false;
    loaded = false;
    loading = false;
    error = null;
    query = '';
    unreadOnly = false;
    notifyListeners();
  }
}
