import 'package:flutter/foundation.dart';

import '../../core/api/upcx_api.dart';
import '../../core/models/chat_models.dart';

/// The conversation list behind the Chats tab and its unread badge.
class InboxController extends ChangeNotifier {
  InboxController(this.api);

  final UpcxApi api;
  final List<ConversationSummary> _items = [];
  bool loading = false;
  bool loaded = false;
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

  /// Conversations with unread messages; drives the Chats badge.
  int get unreadConversations =>
      _items.where((item) => item.unreadCount > 0).length;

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
      await _fetch();
    } catch (e) {
      error = userMessage(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Quiet refresh: a failed attempt keeps the rows already on screen.
  Future<void> refresh() async {
    try {
      await _fetch();
      error = null;
    } catch (_) {
      // The previous list stays visible until the next attempt.
    }
    notifyListeners();
  }

  Future<void> _fetch() async {
    final data = await api.call('/conversations') as List;
    _items
      ..clear()
      ..addAll([
        for (final item in data)
          ConversationSummary.fromJson(Map<String, dynamic>.from(item as Map)),
      ]);
    loaded = true;
  }

  void setUnreadOnly(bool value) {
    unreadOnly = value;
    notifyListeners();
  }

  void setQuery(String value) {
    query = value;
    notifyListeners();
  }

  void clear() {
    _items.clear();
    loaded = false;
    loading = false;
    error = null;
    query = '';
    unreadOnly = false;
    notifyListeners();
  }
}
