import '../../core/l10n/locale_controller.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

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
    create: (context) =>
        CatalogController(api: context.read<UpcxApi>())..load(),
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
              padding: const EdgeInsets.fromLTRB(upcxGutter, 4, upcxGutter, 8),
              sliver: SliverList.list(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UiText(
                              name == null
                                  ? 'Hola'
                                  : 'Hola, ${firstName(name)}',
                              style: displayStyle(),
                            ),
                            const UiText(
                              'Encuentra lo que necesitas en tu campus.',
                              style: TextStyle(color: upcxMuted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      const NotificationsButton(),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _searchField(context, catalog),
                  const SizedBox(height: 4),
                  _filterChips(context, catalog),
                  const SizedBox(height: 4),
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
          if (!empty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(upcxGutter, 12, upcxGutter, 16),
                child: _TipCard(),
              ),
            ),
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

  Widget _filterChips(BuildContext context, CatalogController catalog) {
    final filters = catalog.filters;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // A long filter keeps sliding up to the edge of the screen.
      clipBehavior: Clip.none,
      child: Row(
        children: [
          _FilterChipButton(
            label: filters.campus.isEmpty ? 'Campus' : filters.campus,
            active: filters.campus.isNotEmpty,
            onTap: () => _openFilters(context),
          ),
          const SizedBox(width: 8),
          _FilterChipButton(
            label: filters.category.isEmpty ? 'Categoría' : filters.category,
            active: filters.category.isNotEmpty,
            onTap: () => _openFilters(context),
          ),
          const SizedBox(width: 8),
          _FilterChipButton(
            label: filters.type.isEmpty
                ? 'Tipo'
                : listingTypeLabel(filters.type),
            active: filters.type.isNotEmpty,
            onTap: () => _openFilters(context),
          ),
          const SizedBox(width: 8),
          _FilterChipButton(
            label: filters.hasPrice ? _priceLabel(filters) : 'Precio',
            active: filters.hasPrice,
            onTap: () => _openFilters(context),
          ),
        ],
      ),
    );
  }

  List<Widget> _results(
    BuildContext context,
    CatalogController catalog,
    SavedController saved,
  ) {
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
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: upcxGutter),
        sliver: SliverGrid.builder(
          gridDelegate: _gridDelegate,
          itemCount: catalog.items.length,
          itemBuilder: (context, index) {
            final listing = catalog.items[index];
            return ListingCard(
              listing: listing,
              saved: saved.isSaved(listing.id, fallback: listing.isFavorite),
              onOpen: () async {
                await context.push('/aviso/${listing.id}', extra: listing);
                if (context.mounted) await catalog.refresh();
              },
              onToggleSaved: () => toggleSaved(context, listing),
            );
          },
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
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(height: 24, child: VerticalDivider(width: 1)),
      IconButton(
        tooltip: translate('Filtrar avisos'),
        onPressed: onPressed,
        icon: Badge.count(
          count: count,
          isLabelVisible: count > 0,
          backgroundColor: upcxGranate,
          child: const Icon(Icons.tune, color: upcxGranate),
        ),
      ),
    ],
  );
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? upcxGranate : upcxInk;
    // Thirty-two points to the eye, forty-eight to the finger.
    return ActionChip(
      onPressed: onTap,
      backgroundColor: active ? upcxRose : Colors.white,
      side: BorderSide(color: active ? upcxGranate : upcxLine),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          UiText(label, style: TextStyle(color: color)),
          const SizedBox(width: 2),
          Icon(
            Icons.keyboard_arrow_down,
            size: 16,
            color: active ? upcxGranate : upcxMuted,
          ),
        ],
      ),
    );
  }
}

class _TipCard extends StatelessWidget {
  const _TipCard();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: upcxSand,
      borderRadius: BorderRadius.circular(upcxRadiusCard),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.lightbulb_outline, color: upcxGranate, size: 20),
        SizedBox(width: 8),
        Expanded(
          child: UiText(
            'Antes de quedar, acuerda el encuentro en un punto público del campus y revisa el producto.',
            style: TextStyle(fontSize: 13),
          ),
        ),
      ],
    ),
  );
}
