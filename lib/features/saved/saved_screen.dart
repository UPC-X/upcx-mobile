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
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  TabActivity? _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = context.read<TabActivity?>();
    _tabs?.addListener(_onTabVisit);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(context.read<SavedController>().ensureLoaded());
      }
    });
  }

  /// A listing may have been sold or paused since it was last read.
  void _onTabVisit() {
    if (_tabs?.index == 1) {
      unawaited(context.read<SavedController>().refresh());
    }
  }

  @override
  void dispose() {
    _tabs?.removeListener(_onTabVisit);
    super.dispose();
  }

  Future<void> _open(Listing listing) async {
    final saved = context.read<SavedController>();
    await context.push<void>('/aviso/${listing.id}');
    if (mounted) await saved.refresh();
  }

  Future<void> _remove(Listing listing) async {
    final saved = context.read<SavedController>();
    final messenger = ScaffoldMessenger.of(context);
    final index = saved.items.indexWhere((item) => item.id == listing.id);
    final error = await saved.remove(listing);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: UiText(error)));
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const UiText('Quitado de guardados'),
          action: SnackBarAction(
            label: 'Deshacer',
            onPressed: () => unawaited(_undo(saved, messenger, listing, index)),
          ),
        ),
      );
  }

  Future<void> _undo(
    SavedController saved,
    ScaffoldMessengerState messenger,
    Listing listing,
    int index,
  ) async {
    final error = await saved.save(listing, index: index < 0 ? 0 : index);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: UiText(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = context.watch<SavedController>();
    final count = saved.total;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: saved.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(upcxGutter, 12, upcxGutter, 16),
          children: [
            UiText('Guardados', style: displayStyle()),
            const SizedBox(height: 4),
            UiText(
              count == 0
                  ? 'Tus avisos favoritos'
                  : count == 1
                  ? '1 aviso guardado'
                  : '$count avisos guardados',
              style: const TextStyle(color: upcxMuted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            ..._content(context, saved),
            if (saved.hasMore)
              TextButton(
                onPressed: saved.loadingMore || saved.loading
                    ? null
                    : saved.loadMore,
                child: UiText(saved.loadingMore ? 'Cargando…' : 'Cargar más'),
              ),
            if (saved.error != null && saved.items.isNotEmpty)
              UiText(saved.error!, style: const TextStyle(color: upcxGranate)),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, SavedController saved) {
    if (saved.loading && saved.items.isEmpty) {
      return [
        for (var i = 0; i < 3; i++)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: SizedBox(height: 96, child: SkeletonBlock()),
          ),
      ];
    }
    if (saved.error != null && saved.items.isEmpty) {
      return [
        StateMessage(
          icon: Icons.cloud_off_outlined,
          title: 'No pudimos cargar tus guardados',
          message: saved.error!,
          actionLabel: 'Reintentar',
          onAction: saved.load,
        ),
      ];
    }
    if (saved.items.isEmpty) {
      return [
        StateMessage(
          icon: Icons.favorite_border,
          title: 'Aún no tienes avisos guardados',
          message: 'Toca el corazón en un aviso para verlo aquí.',
          actionLabel: 'Explorar avisos',
          onAction: () => context.go('/inicio'),
        ),
      ];
    }
    return [
      for (final listing in saved.items)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _SavedRow(
            listing: listing,
            onOpen: () => unawaited(_open(listing)),
            onRemove: () => _remove(listing),
          ),
        ),
    ];
  }
}

class _SavedRow extends StatelessWidget {
  const _SavedRow({
    required this.listing,
    required this.onOpen,
    required this.onRemove,
  });

  final Listing listing;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final api = context.read<UpcxApi>();
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(upcxRadiusCard),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(upcxRadiusControl),
                child: SizedBox(
                  width: 80,
                  height: 80,
                  child: ListingPhoto(
                    url: api.image(listing.imageId, thumb: true),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listing.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    UiText(
                      formatPrice(listing.price),
                      style: displayStyle(size: 16),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusChip(status: listing.status),
                        UiText(
                          listing.campus,
                          style: const TextStyle(
                            color: upcxMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: translate('Quitar de guardados'),
                onPressed: onRemove,
                icon: const Icon(Icons.favorite, color: upcxGranate),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
