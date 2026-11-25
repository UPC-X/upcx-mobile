import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../core/api/upcx_api.dart';
import '../../core/models/models.dart';
import '../../core/performance_marks.dart';
import 'catalog_filters.dart';

/// Holds the marketplace list for the current filters, paged by offset.
class CatalogController extends ChangeNotifier {
  CatalogController({required this.api, this.pageSize = 20});

  final UpcxApi api;
  final int pageSize;
  final List<Listing> _items = [];
  CatalogFilters filters = const CatalogFilters();
  Meta? meta;
  DateTime? _refreshedAt;

  /// Called after a search the student asked for: how many filters, how many
  /// results and whether there was text, never the text or the values.
  void Function(int filters, int results, bool hasQuery)? onSearched;

  Future<void> ensureFresh() =>
      _refreshedAt != null &&
          DateTime.now().difference(_refreshedAt!) < const Duration(seconds: 60)
      ? Future.value()
      : refresh();
  int total = 0;
  bool loading = false;
  bool loadingMore = false;
  String? error;
  int _generation = 0;
  bool _refreshing = false;
  bool _disposed = false;

  late final List<Listing> items = UnmodifiableListView(_items);

  bool get hasMore => _items.length < total;

  Future<void> load() async {
    if (loading || loadingMore || _refreshing) return;
    loading = true;
    final generation = _generation;
    if (_items.isEmpty) {
      final query = filters.toQuery(limit: pageSize, offset: 0);
      final cached = await api.snapshot('/listings', query: query);
      if (_disposed || generation != _generation) return;
      final rows = cachedRows(cached, Listing.fromJson);
      if (rows != null) {
        _items.addAll(rows);
        if (_items.isNotEmpty) PerformanceMarks.mark('catalog_cached_content');
        total =
            int.tryParse(cached!.header('X-Total-Count') ?? '') ??
            _items.length;
        notifyListeners();
      }
    }
    await Future.wait([_fetch(reset: true), _ensureMeta()]);
  }

  Future<void> loadMore() {
    if (loading || loadingMore || _refreshing || !hasMore) {
      return Future.value();
    }
    return _fetch(reset: false);
  }

  /// Replaces the visible pages without clearing them or moving the scroll.
  /// The API accepts at most 100 rows per request, even for a long catalog.
  Future<void> refresh() async {
    if (loading || loadingMore || _refreshing) return;
    _refreshing = true;
    final generation = ++_generation;
    final target = _items.length > pageSize ? _items.length : pageSize;
    final fresh = <Listing>[];
    var freshTotal = total;
    try {
      do {
        final remaining = target - fresh.length;
        final response = await api.send(
          '/listings',
          query: filters.toQuery(
            limit: remaining.clamp(1, 100),
            offset: fresh.length,
          ),
        );
        if (generation != _generation) return;
        final page = [
          for (final item in response.data as List)
            Listing.fromJson(Map<String, dynamic>.from(item as Map)),
        ];
        fresh.addAll(page);
        freshTotal =
            int.tryParse(response.header('X-Total-Count') ?? '') ??
            fresh.length;
        if (page.isEmpty) break;
      } while (fresh.length < target && fresh.length < freshTotal);
      _items
        ..clear()
        ..addAll(fresh);
      total = freshTotal;
      _refreshedAt = DateTime.now();
      error = null;
    } catch (_) {
      // A temporary failure leaves the last successful catalog available.
    } finally {
      _refreshing = false;
      if (generation == _generation) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }

  Future<void> applyFilters(CatalogFilters next) {
    filters = next;
    return _fetch(reset: true, otherFilters: true);
  }

  Future<void> _ensureMeta() async {
    if (meta != null) {
      return;
    }
    try {
      final cached = await api.snapshot('/meta');
      if (_disposed) return;
      if (cached?.data is Map) {
        meta = Meta.fromJson(Map<String, dynamic>.from(cached!.data as Map));
        notifyListeners();
      }
      final data = await api.metadata();
      if (_disposed) return;
      meta = Meta.fromJson(Map<String, dynamic>.from(data as Map));
      notifyListeners();
    } catch (_) {
      // The filter options stay unavailable; the list can still load.
    }
  }

  Future<void> _fetch({required bool reset, bool otherFilters = false}) async {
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
      if (_items.isNotEmpty) PerformanceMarks.mark('catalog_network_content');
      _refreshedAt = DateTime.now();
      if (otherFilters) {
        final applied = [
          filters.campus,
          filters.category,
          filters.condition,
          filters.type,
        ].where((value) => value.isNotEmpty).length;
        onSearched?.call(
          applied + (filters.hasPrice ? 1 : 0),
          total,
          filters.query.trim().isNotEmpty,
        );
      }
    } catch (e) {
      if (generation != _generation) {
        return;
      }
      error = userMessage(e);
      // A refresh keeps the last usable page when it cannot reach the API, but
      // rows of the previous filters must not pass for results of these.
      if (otherFilters) {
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
