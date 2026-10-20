import 'package:flutter/foundation.dart';

import '../api/upcx_api.dart';
import '../models/models.dart';

class SavedController extends ChangeNotifier {
  SavedController(this.api);

  final UpcxApi api;
  final List<Listing> _items = [];
  final Set<String> _ids = {};
  bool loading = false;
  bool loaded = false;
  String? error;

  List<Listing> get items => List.unmodifiable(_items);

  bool isSaved(String id) => _ids.contains(id);

  /// Loads the favorites once; later calls reuse what is already in memory.
  Future<void> ensureLoaded() {
    if (loaded || loading) {
      return Future.value();
    }
    return load();
  }

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await api.call('/me/favorites') as List;
      final listings = [
        for (final item in data)
          Listing.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
      _items
        ..clear()
        ..addAll(listings);
      _ids
        ..clear()
        ..addAll(listings.map((item) => item.id));
      loaded = true;
    } catch (e) {
      error = userMessage(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Returns an error message, or null when the listing was saved.
  Future<String?> save(Listing listing, {int index = 0}) async {
    if (_ids.contains(listing.id)) {
      return null;
    }
    final at = index > _items.length ? _items.length : index;
    _items.insert(at, listing);
    _ids.add(listing.id);
    notifyListeners();
    try {
      await api.call('/me/favorites/${listing.id}', method: 'PUT');
      return null;
    } catch (e) {
      _items.removeWhere((item) => item.id == listing.id);
      _ids.remove(listing.id);
      notifyListeners();
      return userMessage(e);
    }
  }

  /// Returns an error message, or null when the listing was removed.
  Future<String?> remove(Listing listing) async {
    final index = _items.indexWhere((item) => item.id == listing.id);
    if (index < 0) {
      return null;
    }
    _items.removeAt(index);
    _ids.remove(listing.id);
    notifyListeners();
    try {
      await api.call('/me/favorites/${listing.id}', method: 'DELETE');
      return null;
    } catch (e) {
      _items.insert(index, listing);
      _ids.add(listing.id);
      notifyListeners();
      return userMessage(e);
    }
  }

  void clear() {
    _items.clear();
    _ids.clear();
    loaded = false;
    error = null;
    notifyListeners();
  }
}
