import '../../core/l10n/locale_controller.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/analytics/analytics_controller.dart';
import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/models/models.dart';
import '../../core/router/tab_activity.dart';
import '../../core/session/saved_controller.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import '../saved/saved_actions.dart';
import '../notifications/notifications_screen.dart';
import 'catalog_controller.dart';
import 'catalog_filters.dart';
import 'catalog_filters_sheet.dart';

const _gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: 2,
  mainAxisSpacing: 12,
  crossAxisSpacing: 12,
  childAspectRatio: 0.8,
);

class CatalogScreen extends StatelessWidget {
  const CatalogScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) {
      final analytics = analyticsOf(context);
      return CatalogController(api: context.read<UpcxApi>())
        ..onSearched = analytics == null
            ? null
            : (filters, results, hasQuery) async {
                await analytics.ensureLoaded();
                analytics.track('search_completed', {
                  'filters': filters,
                  'results': results,
                  'has_query': hasQuery,
                });
              }
        ..load();
    },
    child: const _CatalogView(),
  );
}

class _CatalogView extends StatefulWidget {
  const _CatalogView();

  @override
  State<_CatalogView> createState() => _CatalogViewState();
}

class _CatalogViewState extends State<_CatalogView> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  late final StreamSubscription<void> _blocks;
  TabActivity? _tabs;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    _blocks = context.read<UpcxApi>().blockChanges.listen((_) => _reload());
    _tabs = context.read<TabActivity?>();
    _tabs?.addListener(_onTabVisit);
  }

  void _onTabVisit() {
    if (_tabs?.index == 0) {
      unawaited(context.read<CatalogController>().ensureFresh());
    }
  }

  @override
  void dispose() {
    unawaited(_blocks.cancel());
    _tabs?.removeListener(_onTabVisit);
    _scroll
      ..removeListener(_maybeLoadMore)
      ..dispose();
    _search.dispose();
    super.dispose();
  }

  void _reload() => unawaited(context.read<CatalogController>().load());

  void _maybeLoadMore() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 600) {
      unawaited(context.read<CatalogController>().loadMore());
    }
  }

  Future<void> _openFilters(BuildContext context) async {
    final catalog = context.read<CatalogController>();
    final next = await showModalBottomSheet<CatalogFilters>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) =>
          CatalogFiltersSheet(current: catalog.filters, meta: catalog.meta),
    );
    if (next != null) {
      _search.text = next.query;
      await catalog.applyFilters(next);
    }
  }

  void _clearFilters(CatalogController catalog) {
    _search.clear();
    unawaited(catalog.applyFilters(const CatalogFilters()));
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogController>();
    final saved = context.watch<SavedController>();
    final name = context.select<SessionController, String?>(
      (session) => session.me?.name,
    );
    final empty = catalog.items.isEmpty;

    return RefreshIndicator(
      onRefresh: catalog.load,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverPadding(
              padding: const EdgeInsets.fromLTRB(upcxGutter, 8, upcxGutter, 8),
              sliver: SliverList.list(
                children: [
                  TabTitle(
                    name == null ? 'Hola' : 'Hola, ${firstName(name)}',
                    trailing: const NotificationsButton(),
                  ),
                  const SizedBox(height: 8),
                  _searchField(context, catalog),
                  if (catalog.filters.activeCount > 0) ...[
                    const SizedBox(height: 4),
                    _activeFilters(context, catalog),
                  ] else
                    const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: UiText(
                          'Avisos recientes',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      if (!(catalog.loading && empty))
                        UiText(
                          countLabel(catalog.total, 'resultado', 'resultados'),
                          style: const TextStyle(
                            color: upcxMuted,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          ..._results(context, catalog, saved),
          if (catalog.loadingMore)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
          if (catalog.error != null && !empty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: TextButton(
                    onPressed: catalog.loadMore,
                    child: const UiText('No se pudo cargar más. Reintentar'),
                  ),
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ),
    );
  }

  Widget _searchField(BuildContext context, CatalogController catalog) =>
      TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        onSubmitted: (text) =>
            catalog.applyFilters(catalog.filters.withQuery(text.trim())),
        decoration: localizedInputDecoration(
          context,
          hintText: 'Buscar en avisos',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _FilterButton(
            count: catalog.filters.activeCount,
            onPressed: () => _openFilters(context),
          ),
        ),
      );

  /// Only what narrows the catalog right now; each one comes off with its ×.
  Widget _activeFilters(BuildContext context, CatalogController catalog) {
    final f = catalog.filters;
    CatalogFilters without({
      bool campus = false,
      bool category = false,
      bool condition = false,
      bool type = false,
      bool price = false,
    }) => CatalogFilters(
      query: f.query,
      campus: campus ? '' : f.campus,
      category: category ? '' : f.category,
      condition: condition ? '' : f.condition,
      type: type ? '' : f.type,
      minPrice: price ? null : f.minPrice,
      maxPrice: price ? null : f.maxPrice,
      sort: f.sort,
    );
    Widget chip(String label, CatalogFilters next) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InputChip(
        label: UiText(label, style: const TextStyle(color: upcxGranate)),
        backgroundColor: upcxRose,
        side: const BorderSide(color: upcxGranate),
        deleteIcon: const Icon(Icons.close, size: 16, color: upcxGranate),
        deleteButtonTooltipMessage: translate('Quitar filtro'),
        onPressed: () => _openFilters(context),
        onDeleted: () => unawaited(catalog.applyFilters(next)),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // A long filter keeps sliding up to the edge of the screen.
      clipBehavior: Clip.none,
      child: Row(
        children: [
          if (f.campus.isNotEmpty) chip(f.campus, without(campus: true)),
          if (f.category.isNotEmpty) chip(f.category, without(category: true)),
          if (f.type.isNotEmpty)
            chip(listingTypeLabel(f.type), without(type: true)),
          if (f.condition.isNotEmpty)
            chip(f.condition, without(condition: true)),
          if (f.hasPrice) chip(_priceLabel(f), without(price: true)),
        ],
      ),
    );
  }

  List<Widget> _results(
    BuildContext context,
    CatalogController catalog,
    SavedController saved,
  ) {
    final myId = context.select<SessionController, String?>(
      (session) => session.me?.id,
    );
    if (catalog.loading && catalog.items.isEmpty) {
      return [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: upcxGutter),
          sliver: SliverGrid.builder(
            gridDelegate: _gridDelegate,
            itemCount: 4,
            itemBuilder: (context, index) => const SkeletonBlock(),
          ),
        ),
      ];
    }
    if (catalog.error != null && catalog.items.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StateMessage(
            icon: Icons.cloud_off_outlined,
            title: 'No pudimos cargar los avisos',
            message: catalog.error!,
            actionLabel: 'Reintentar',
            onAction: catalog.load,
          ),
        ),
      ];
    }
    if (catalog.items.isEmpty) {
      final canReset = !catalog.filters.isDefault;
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StateMessage(
            icon: canReset ? Icons.search_off : Icons.storefront_outlined,
            title: canReset
                ? 'Sin resultados'
                : 'Todavía no hay avisos disponibles',
            message: canReset
                ? 'Prueba con otra búsqueda o quita algunos filtros.'
                : 'Puedes publicar un aviso para que otros estudiantes lo encuentren.',
            actionLabel: canReset ? 'Limpiar filtros' : 'Publicar un aviso',
            onAction: canReset
                ? () => _clearFilters(catalog)
                : () => context.go('/publicar'),
          ),
        ),
      ];
    }
    // Two columns that never line up row by row: tall and short cards
    // alternate, so the wall of listings has a rhythm of its own.
    final items = catalog.items;
    final showCampus = catalog.filters.campus.isEmpty;
    Widget column(int side) => SliverPadding(
      padding: EdgeInsets.only(left: side * 6, right: (1 - side) * 6),
      sliver: SliverList.builder(
        itemCount: (items.length + 1 - side) ~/ 2,
        itemBuilder: (context, row) {
          final listing = items[row * 2 + side];
          final isSaved = saved.isSaved(
            listing.id,
            fallback: listing.isFavorite,
          );
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AspectRatio(
              aspectRatio: (row + side).isEven ? 0.74 : 0.9,
              child: ListingCard(
                listing: listing,
                saved: isSaved,
                showCampus: showCampus,
                onOpen: () async {
                  await context.push('/aviso/${listing.id}', extra: listing);
                  if (context.mounted) await catalog.refresh();
                },
                onToggleSaved: listing.sellerId == myId && !isSaved
                    ? null
                    : () => toggleSaved(context, listing),
              ),
            ),
          );
        },
      ),
    );
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: upcxGutter),
        sliver: SliverCrossAxisGroup(
          slivers: [
            SliverCrossAxisExpanded(flex: 1, sliver: column(0)),
            SliverCrossAxisExpanded(flex: 1, sliver: column(1)),
          ],
        ),
      ),
    ];
  }
}

String _priceLabel(CatalogFilters filters) {
  final min = filters.minPrice;
  final max = filters.maxPrice;
  if (min != null && max != null) {
    return 'S/ ${_amount(min)} – ${_amount(max)}';
  }
  if (min != null) {
    return 'Desde S/ ${_amount(min)}';
  }
  return 'Hasta S/ ${_amount(max ?? 0)}';
}

String _amount(double value) =>
    value % 1 == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: translate('Filtrar avisos'),
    onPressed: onPressed,
    icon: Badge.count(
      count: count,
      isLabelVisible: count > 0,
      backgroundColor: upcxGranate,
      child: const Icon(Icons.tune, color: upcxGranate),
    ),
  );
}
