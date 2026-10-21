import 'package:flutter/foundation.dart';

import '../api/upcx_api.dart';
import '../models/models.dart';

class SavedController extends ChangeNotifier {
  SavedController(this.api);

  final UpcxApi api;
  final List<Listing> _items = [];
  final Map<String, bool> _states = {};
  static const pageSize = 20;
  int total = 0;
  int _offset = 0;
  int _generation = 0;
  int _sessionGeneration = 0;
  bool loading = false;
  bool loadingMore = false;
  bool loaded = false;
  String? error;

  List<Listing> get items => List.unmodifiable(_items);

  bool isSaved(String id, {bool fallback = false}) => _states[id] ?? fallback;

  bool get hasMore => _offset < total;

  /// Loads the favorites once; later calls reuse what is already in memory.
  Future<void> ensureLoaded() {
    if (loaded || loading) {
      return Future.value();
    }
    return load();
  }

  Future<void> load() => _fetch(reset: true);

  Future<void> loadMore() => loading || loadingMore || !hasMore
      ? Future.value()
      : _fetch(reset: false);

  Future<void> _fetch({required bool reset}) async {
    final generation = ++_generation;
    final offset = reset ? 0 : _offset;
    loading = reset;
    loadingMore = !reset;
    error = null;
    notifyListeners();
    try {
      final response = await api.send(
        '/me/favorites',
        query: {'limit': '$pageSize', 'offset': '$offset'},
      );
      if (generation != _generation) return;
      final listings = [
        for (final item in response.data as List)
          Listing.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
      total =
          int.tryParse(response.header('X-Total-Count') ?? '') ??
          offset + listings.length;
      _offset = offset + listings.length;
      if (reset) {
        for (final item in _items) {
          _states.remove(item.id);
        }
        _items.clear();
      }
      for (final item in listings) {
        _states[item.id] = true;
        if (!_items.any((row) => row.id == item.id)) _items.add(item);
      }
      loaded = true;
    } catch (e) {
      if (generation == _generation) error = userMessage(e);
    } finally {
      if (generation == _generation) {
        loading = false;
        loadingMore = false;
        notifyListeners();
      }
    }
  }

  /// Returns an error message, or null when the listing was saved.
  Future<String?> save(Listing listing, {int index = 0}) async {
    if (isSaved(listing.id)) {
      return null;
    }
    final generation = _sessionGeneration;
    final at = index > _items.length ? _items.length : index;
    _items.insert(at, listing);
    _states[listing.id] = true;
    if (loaded) {
      total++;
      _offset++;
    }
    notifyListeners();
    try {
      await api.call('/me/favorites/${listing.id}', method: 'PUT');
      return null;
    } catch (e) {
      if (generation != _sessionGeneration) return userMessage(e);
      _items.removeWhere((item) => item.id == listing.id);
      _states[listing.id] = false;
      if (loaded) {
        total--;
        _offset--;
      }
      notifyListeners();
      return userMessage(e);
    }
  }

  /// Returns an error message, or null when the listing was removed.
  Future<String?> remove(Listing listing) async {
    final generation = _sessionGeneration;
    final index = _items.indexWhere((item) => item.id == listing.id);
    if (index >= 0) _items.removeAt(index);
    _states[listing.id] = false;
    if (loaded && total > 0) total--;
    if (index >= 0 && loaded) _offset--;
    notifyListeners();
    try {
      await api.call('/me/favorites/${listing.id}', method: 'DELETE');
      return null;
    } catch (e) {
      if (generation != _sessionGeneration) return userMessage(e);
      if (index >= 0) {
        _items.insert(index, listing);
        if (loaded) _offset++;
      }
      _states[listing.id] = true;
      if (loaded) total++;
      notifyListeners();
      return userMessage(e);
    }
  }

  void clear() {
    _items.clear();
    _states.clear();
    _generation++;
    _sessionGeneration++;
    _offset = 0;
    total = 0;
    loading = false;
    loadingMore = false;
    loaded = false;
    error = null;
    notifyListeners();
  }
}
