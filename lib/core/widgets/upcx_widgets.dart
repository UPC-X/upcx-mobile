import '../l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../api/upcx_api.dart';
import '../format.dart';
import '../models/models.dart';
import '../theme/upcx_theme.dart';

String listingStatusLabel(String status) => switch (status) {
  'available' => 'Disponible',
  'reserved' => 'Reservado',
  'sold' => 'Vendido',
  'paused' => 'Pausado',
  'withdrawn' => 'Retirado',
  _ => status,
};

class UpcxBottomBar extends StatelessWidget {
  const UpcxBottomBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.chatBadge = 0,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final int chatBadge;

  /// Everything in a tab but its label: margins, indicator and icon.
  static const _tabChrome = 44.0;

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return LayoutBuilder(
      builder: (context, constraints) => DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: upcxLine)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: _barHeight(context, constraints.maxWidth),
            child: Row(
              children: [
                _tab(0, Icons.home_outlined, Icons.home, 'Inicio'),
                _tab(1, Icons.favorite_border, Icons.favorite, 'Guardados'),
                _publish(),
                _tab(
                  3,
                  Icons.chat_bubble_outline,
                  Icons.chat_bubble,
                  'Chats',
                  badge: chatBadge,
                ),
                _tab(4, Icons.person_outline, Icons.person, 'Perfil'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double _barHeight(BuildContext context, double width) {
    var labelHeight = 0.0;
    for (final label in ['Inicio', 'Guardados', 'Chats', 'Perfil']) {
      final painter = TextPainter(
        text: TextSpan(
          text: translate(label),
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            height: 1.25,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 2,
      )..layout(maxWidth: width / 5);
      if (painter.height > labelHeight) labelHeight = painter.height;
      painter.dispose();
    }
    return (_tabChrome + labelHeight).clamp(60, double.infinity);
  }

  Widget _tab(
    int index,
    IconData icon,
    IconData selectedIcon,
    String label, {
    int badge = 0,
  }) {
    final selected = index == currentIndex;
    final color = selected ? upcxGranate : upcxMuted;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: () => onTap(index),
          child: Column(
            children: [
              _indicator(selected),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(selected ? selectedIcon : icon, color: color, size: 24),
                  if (badge > 0)
                    Positioned(
                      right: -10,
                      top: -2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: upcxGranate,
                          border: Border.all(color: Colors.white, width: 1.5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: UiText(
                          '$badge',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              UiText(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  height: 1.25,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The plus is an action that everyone reads as such, so it shows no label;
  /// screen readers and a long press still name it.
  Widget _publish() {
    final selected = currentIndex == 2;
    return Expanded(
      child: Tooltip(
        message: translate('Publicar'),
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          selected: selected,
          label: translate('Publicar'),
          child: InkWell(
            onTap: () => onTap(2),
            child: Column(
              children: [
                _indicator(selected),
                Container(
                  width: 46,
                  height: 42,
                  decoration: BoxDecoration(
                    color: selected ? upcxGranateDeep : upcxGranate,
                    borderRadius: BorderRadius.circular(upcxRadiusCard),
                  ),
                  child: const Icon(Icons.add, color: Colors.white, size: 24),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The filled icon, its colour and the weight of the label already say
  /// which tab is open; no bar on top repeats it.
  Widget _indicator(bool selected) => const SizedBox(height: 12);
}

class ListingCard extends StatelessWidget {
  const ListingCard({
    super.key,
    required this.listing,
    required this.saved,
    required this.onOpen,
    required this.onToggleSaved,
    this.showCampus = true,
  });

  final Listing listing;
  final bool saved;
  final VoidCallback onOpen;

  /// False while the catalog is filtered by campus: every card would carry
  /// the same stamp.
  final bool showCampus;

  /// Null on the student's own listing, which shows no heart.
  final VoidCallback? onToggleSaved;

  @override
  Widget build(BuildContext context) {
    final api = context.read<UpcxApi>();
    final theme = Theme.of(context);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(upcxRadiusCard),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ListingPhoto(url: api.image(listing.imageId, thumb: true)),
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: PriceTag(price: listing.price),
                    ),
                  ),
                  if (showCampus)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: CampusStamp(campus: listing.campus),
                    ),
                  if (onToggleSaved != null)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: IconButton(
                        tooltip: translate(
                          saved ? 'Quitar de guardados' : 'Guardar aviso',
                        ),
                        onPressed: onToggleSaved,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          fixedSize: const Size.square(34),
                          minimumSize: const Size.square(34),
                          padding: EdgeInsets.zero,
                          iconSize: 18,
                        ),
                        icon: Icon(
                          saved ? Icons.favorite : Icons.favorite_border,
                          color: upcxGranate,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    listing.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    listing.sellerName.trim().isEmpty
                        ? listing.campus
                        : shortName(listing.sellerName),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: upcxMuted, fontSize: 12),
                  ),
                  if (listing.sellerReviewCount > 0 ||
                      listing.sellerSalesCount > 0)
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (listing.sellerReviewCount > 0)
                          SellerRating(rating: listing.sellerRating),
                        if (listing.sellerSalesCount > 0)
                          UiText(
                            countLabel(
                              listing.sellerSalesCount,
                              'venta',
                              'ventas',
                            ),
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
          ],
        ),
      ),
    );
  }
}

/// The campus in the students' own shorthand, stamped over the photo by the
/// app; the photo itself is never altered.
class CampusStamp extends StatelessWidget {
  const CampusStamp({super.key, required this.campus});

  final String campus;

  @override
  Widget build(BuildContext context) => Semantics(
    label: campus,
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(upcxRadiusBadge),
      ),
      child: Text(
        campusTag(campus),
        style: const TextStyle(
          color: upcxInk,
          fontSize: 11,
          height: 1.3,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

/// The seller's average next to the name: earned only by trades closed here.
class SellerRating extends StatelessWidget {
  const SellerRating({super.key, required this.rating});

  final double rating;

  @override
  Widget build(BuildContext context) => Semantics(
    label: translate('{rating} de 5')
        .replaceFirst('{rating}', rating.toStringAsFixed(1)),
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.star_rounded, size: 14, color: upcxAmber),
        const SizedBox(width: 2),
        Text(
          rating.toStringAsFixed(1),
          style: const TextStyle(
            color: upcxInk,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

/// The price as a label on the photo: the one mark every listing carries.
class PriceTag extends StatelessWidget {
  const PriceTag({super.key, required this.price});

  final num price;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: upcxInk,
      borderRadius: BorderRadius.circular(upcxRadiusBadge),
    ),
    child: UiText(
      formatPrice(price),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: displayStyle(size: 14, color: Colors.white),
    ),
  );
}

/// The title of a tab, on the same line and at the same height in all of them.
class TabTitle extends StatelessWidget {
  const TabTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Row(
      children: [
        Expanded(child: UiText(title, style: displayStyle())),
        ?trailing,
      ],
    ),
  );
}

class ListingPhoto extends StatelessWidget {
  const ListingPhoto({super.key, required this.url, this.fit = BoxFit.cover});

  final String url;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => CachedNetworkImage(
    imageUrl: url,
    memCacheWidth:
        (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context))
            .round()
            .clamp(1, 1600),
    fit: fit,
    placeholder: (context, url) => const ColoredBox(color: upcxSand),
    errorWidget: (context, url, error) => const ColoredBox(
      color: upcxSand,
      child: Center(
        child: Icon(Icons.image_outlined, color: upcxMuted, size: 32),
      ),
    ),
  );
}

class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({super.key, required this.name, this.radius = 24});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: radius,
    backgroundColor: upcxRose,
    child: UiText(
      initialsOf(name),
      style: TextStyle(
        color: upcxGranate,
        fontWeight: FontWeight.w800,
        fontSize: radius * 0.7,
      ),
    ),
  );
}

/// The currency before a price, visible also while the field is still empty.
class CurrencyPrefix extends StatelessWidget {
  const CurrencyPrefix({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    widthFactor: 1,
    child: UiText(
      'S/',
      style: TextStyle(color: upcxMuted, fontWeight: FontWeight.w500),
    ),
  );
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (color, background) = switch (status) {
      'available' => (upcxTeal, upcxTealSoft),
      'reserved' => (upcxGranateDeep, upcxRose),
      _ => (upcxMuted, upcxSand),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(upcxRadiusBadge),
      ),
      child: UiText(
        listingStatusLabel(status),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

class StarRating extends StatelessWidget {
  const StarRating({super.key, required this.rating, required this.count});

  final double rating;
  final int count;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.star, color: upcxAmber, size: 16),
      const SizedBox(width: 4),
      UiText(
        count == 0
            ? 'Sin reseñas aún'
            : '${rating.toStringAsFixed(1)} · ${countLabel(count, 'reseña', 'reseñas')}',
        style: const TextStyle(color: upcxMuted, fontSize: 13),
      ),
    ],
  );
}

class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24, horizontal: upcxGutter),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 28,
          backgroundColor: upcxRose,
          child: Icon(icon, color: upcxGranate, size: 26),
        ),
        const SizedBox(height: 12),
        UiText(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        UiText(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: upcxMuted),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onAction, child: UiText(actionLabel!)),
        ],
      ],
    ),
  );
}

class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({super.key});

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      color: upcxSand,
      borderRadius: BorderRadius.all(Radius.circular(upcxRadiusCard)),
    ),
  );
}
