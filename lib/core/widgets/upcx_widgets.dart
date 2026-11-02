import '../l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/upcx_api.dart';
import '../format.dart';
import '../models/models.dart';
import '../theme/upcx_theme.dart';

const _amber = Color(0xffb7791f);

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

  @override
  Widget build(BuildContext context) => LayoutBuilder(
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

  double _barHeight(BuildContext context, double width) {
    var labelHeight = 0.0;
    for (final label in [
      'Inicio',
      'Guardados',
      'Publicar',
      'Chats',
      'Perfil',
    ]) {
      final painter = TextPainter(
        text: TextSpan(
          text: translate(label),
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 12,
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
    return (60 + labelHeight).clamp(76, double.infinity);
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
      child: InkWell(
        onTap: () => onTap(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 3,
              width: 28,
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                color: selected ? upcxGranate : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(selected ? selectedIcon : icon, color: color, size: 26),
                if (badge > 0)
                  Positioned(
                    right: -10,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: upcxGranate,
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
            const SizedBox(height: 4),
            UiText(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: color,
                fontSize: 12,
                height: 1.25,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _publish() => Expanded(
    child: InkWell(
      onTap: () => onTap(2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: upcxGranate,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: upcxGranate.withValues(alpha: 0.3),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Icon(Icons.add, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 4),
          const UiText(
            'Publicar',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: upcxMuted,
              fontSize: 12,
              height: 1.25,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}

class ListingCard extends StatelessWidget {
  const ListingCard({
    super.key,
    required this.listing,
    required this.saved,
    required this.onOpen,
    required this.onToggleSaved,
  });

  final Listing listing;
  final bool saved;
  final VoidCallback onOpen;
  final VoidCallback onToggleSaved;

  @override
  Widget build(BuildContext context) {
    final api = context.read<UpcxApi>();
    final theme = Theme.of(context);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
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
                  ListingPhoto(url: api.image(listing.imageId)),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: translate(
                          saved ? 'Quitar de guardados' : 'Guardar aviso',
                        ),
                        onPressed: onToggleSaved,
                        icon: Icon(
                          saved ? Icons.favorite : Icons.favorite_border,
                          color: upcxGranate,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    listing.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  UiText(
                    formatPrice(listing.price),
                    style: displayStyle(size: 19),
                  ),
                  const SizedBox(height: 4),
                  UiText(
                    '${listing.campus} · ${relativeTime(listing.createdAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: upcxMuted, fontSize: 12),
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

class ListingPhoto extends StatelessWidget {
  const ListingPhoto({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => Image.network(
    url,
    fit: BoxFit.cover,
    loadingBuilder: (context, child, progress) =>
        progress == null ? child : const ColoredBox(color: upcxSand),
    errorBuilder: (context, error, stack) => const ColoredBox(
      color: upcxSand,
      child: Center(
        child: Icon(Icons.image_outlined, color: upcxMuted, size: 36),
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: UiText(
        listingStatusLabel(status),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }
}

class VerifiedPill extends StatelessWidget {
  const VerifiedPill({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: upcxTealSoft,
      borderRadius: BorderRadius.circular(999),
    ),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.verified_user_outlined, size: 16, color: upcxTeal),
        SizedBox(width: 6),
        Flexible(
          child: UiText(
            'Correo UPC verificado',
            style: TextStyle(
              color: upcxTeal,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ],
    ),
  );
}

class StarRating extends StatelessWidget {
  const StarRating({super.key, required this.rating, required this.count});

  final double rating;
  final int count;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.star, color: _amber, size: 18),
      const SizedBox(width: 4),
      UiText(
        count == 0
            ? 'Sin reseñas aún'
            : '${rating.toStringAsFixed(1)} · ${countLabel(count, 'reseña', 'reseñas')}',
        style: const TextStyle(color: upcxMuted),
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
    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 32,
          backgroundColor: upcxRose,
          child: Icon(icon, color: upcxGranate, size: 30),
        ),
        const SizedBox(height: 16),
        UiText(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        UiText(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: upcxMuted, height: 1.4),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 20),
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
      borderRadius: BorderRadius.all(Radius.circular(20)),
    ),
  );
}
