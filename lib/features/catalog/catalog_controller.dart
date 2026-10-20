import 'package:flutter/foundation.dart';

import '../../core/api/upcx_api.dart';
import '../../core/models/models.dart';
import 'catalog_filters.dart';

/// Holds the marketplace list for the current filters, paged by offset.
class CatalogController extends ChangeNotifier {
  CatalogController({required this.api, this.pageSize = 20});

  final UpcxApi api;
  final int pageSize;
  final List<Listing> _items = [];
  CatalogFilters filters = const CatalogFilters();
  Meta? meta;
  int total = 0;
  bool loading = false;
  bool loadingMore = false;
  String? error;
  int _generation = 0;

  List<Listing> get items => List.unmodifiable(_items);

  bool get hasMore => _items.length < total;

  Future<void> load() async {
    await Future.wait([_fetch(reset: true), _ensureMeta()]);
  }

  Future<void> loadMore() {
    if (loading || loadingMore || !hasMore) {
      return Future.value();
    }
    return _fetch(reset: false);
  }

  Future<void> applyFilters(CatalogFilters next) {
    filters = next;
    return _fetch(reset: true);
  }

  Future<void> _ensureMeta() async {
    if (meta != null) {
      return;
    }
    try {
      final data = await api.call('/meta');
      meta = Meta.fromJson(Map<String, dynamic>.from(data as Map));
    } catch (_) {
      // The filter options stay unavailable; the list can still load.
    }
  }

  Future<void> _fetch({required bool reset}) async {
    final generation = ++_generation;
    final offset = reset ? 0 : _items.length;
    loading = reset;
    loadingMore = !reset;
    if (reset) {
      error = null;
    }
    notifyListeners();
    try {
      final response = await api.send(
        '/listings',
        query: filters.toQuery(limit: pageSize, offset: offset),
      );
      if (generation != _generation) {
        return;
      }
      final page = [
        for (final item in response.data as List)
          Listing.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
      total =
          int.tryParse(response.header('X-Total-Count') ?? '') ??
          offset + page.length;
      if (reset) {
        _items.clear();
      }
      _items.addAll(page);
    } catch (e) {
      if (generation != _generation) {
        return;
      }
      error = userMessage(e);
      if (reset) {
        _items.clear();
        total = 0;
      }
    } finally {
      if (generation == _generation) {
        loading = false;
        loadingMore = false;
        notifyListeners();
      }
    }
  }
}
