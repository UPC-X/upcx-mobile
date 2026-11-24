import '../../core/l10n/locale_controller.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/analytics/analytics_controller.dart';
import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/models/models.dart';
import '../../core/session/saved_controller.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import '../chats/inbox_controller.dart';
import '../saved/saved_actions.dart';

class ListingDetailScreen extends StatefulWidget {
  const ListingDetailScreen({super.key, required this.id, this.initial});

  final Listing? initial;

  final String id;

  @override
  State<ListingDetailScreen> createState() => _ListingDetailScreenState();
}

class _ListingDetailScreenState extends State<ListingDetailScreen> {
  late Future<Listing> _listing;
  Listing? _visible;
  final _visit = _Visit();
  AnalyticsController? _analytics;
  AppLifecycleListener? _lifecycle;

  /// EX02 (US53): condition B says the conversation continues inside UPC-X.
  bool _contactInApp = false;

  @override
  void initState() {
    super.initState();
    _visible = widget.initial;
    _listing = _fetch();
    _lifecycle = AppLifecycleListener(
      onHide: _visit.pause,
      onShow: _visit.resume,
    );
    unawaited(_listing.then(_startVisit, onError: (Object _) {}));
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    if (_visit.id != null) {
      _analytics?.track('listing_detail_ended', _visit.end());
    }
    super.dispose();
  }

  /// A buyer's visit: viewed, its condition shown, and how it ended.
  Future<void> _startVisit(Listing listing) async {
    final analytics = _analytics = analyticsOf(context);
    if (analytics == null || !mounted) return;
    if (context.read<SessionController>().me?.id == listing.sellerId) return;
    await analytics.ensureLoaded();
    if (!mounted || _visit.id != null || analytics.consent != true) return;
    _visit.start();
    analytics.track('listing_detail_viewed', {'visit': _visit.id!});
    analytics.exposed(AnalyticsController.contactExperiment);
    setState(() {
      _contactInApp =
          analytics.variant(AnalyticsController.contactExperiment) == 'B';
    });
  }

  void _saved() {
    _visit.mark('favorite');
    if (_visit.id != null) {
      _analytics?.track('listing_saved', {'visit': _visit.id!});
    }
  }

  Future<Listing> _fetch() async {
    final data = await context.read<UpcxApi>().call('/listings/${widget.id}');
    return _visible = Listing.fromJson(Map<String, dynamic>.from(data as Map));
  }

  void _retry() {
    setState(() {
      _listing = _fetch();
    });
  }

  /// The API said this listing is no longer available, unlike a failure to
  /// reach it, which leaves what is already on screen.
  static bool _gone(Object? error) =>
      error is ApiException && const [403, 404, 410].contains(error.status);

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/inicio');
    }
  }

  /// Opens a screen that can change this listing, such as the chat where a
  /// deal reserves or sells it, and reads it again on the way back.
  Future<void> _open(String path) async {
    await context.push<void>(path);
    if (!mounted) return;
    final Listing fresh;
    try {
      fresh = await _fetch();
    } catch (error) {
      if (mounted && _gone(error)) {
        setState(() {
          // Its builder only subscribes on the next frame.
          _listing = Future<Listing>.error(error)..ignore();
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _listing = Future.value(fresh);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: FutureBuilder<Listing>(
      future: _listing,
      initialData: _visible,
      builder: (context, snapshot) {
        if (snapshot.hasError && (_visible == null || _gone(snapshot.error))) {
          return SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    tooltip: translate('Volver'),
                    onPressed: _back,
                    icon: const Icon(Icons.arrow_back),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: StateMessage(
                      icon: Icons.search_off,
                      title: 'No pudimos abrir el aviso',
                      message: userMessage(snapshot.error!),
                      actionLabel: 'Reintentar',
                      onAction: _retry,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        final listing = snapshot.data ?? _visible;
        if (listing == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return _DetailView(
          listing: listing,
          onBack: _back,
          onOpen: _open,
          contactInApp: _contactInApp,
          onSaved: _saved,
          onContacted: () => _visit.mark('contact'),
        );
      },
    ),
  );
}

class _DetailView extends StatelessWidget {
  const _DetailView({
    required this.listing,
    required this.onBack,
    required this.onOpen,
    this.contactInApp = false,
    this.onSaved,
    this.onContacted,
  });

  final Listing listing;
  final VoidCallback onBack;
  final Future<void> Function(String path) onOpen;
  final bool contactInApp;
  final VoidCallback? onSaved;
  final VoidCallback? onContacted;

  @override
  Widget build(BuildContext context) {
    final isSaved = context.select<SavedController, bool>(
      (saved) => saved.isSaved(listing.id, fallback: listing.isFavorite),
    );
    final isMine = context.select<SessionController, bool>(
      (session) => session.me?.id == listing.sellerId,
    );
    return Column(
      children: [
        Expanded(
          // Nothing scrolls under the clock, and the way back stays in reach.
          child: SafeArea(
            bottom: false,
            child: Stack(
              children: [
                ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    _ListingGallery(
                      // Other photos start over; the same ones keep their page.
                      key: ValueKey('${listing.id} ${listing.imageIds}'),
                      listing: listing,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        upcxGutter,
                        12,
                        upcxGutter,
                        16,
                      ),
                      child: _Content(listing: listing, onOpen: onOpen),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: [
                      _RoundButton(
                        icon: Icons.arrow_back,
                        tooltip: translate('Volver'),
                        onPressed: onBack,
                      ),
                      const Spacer(),
                      // Saving one's own listing says nothing; one saved
                      // before can still be taken out.
                      if (!isMine || isSaved)
                        _RoundButton(
                          icon: isSaved
                              ? Icons.favorite
                              : Icons.favorite_border,
                          tooltip: translate(
                            isSaved ? 'Quitar de guardados' : 'Guardar aviso',
                          ),
                          color: upcxGranate,
                          onPressed: () {
                            if (!isSaved) onSaved?.call();
                            toggleSaved(context, listing);
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _BottomBar(
          listing: listing,
          isMine: isMine,
          onOpen: onOpen,
          contactInApp: contactInApp,
          onContacted: onContacted,
        ),
      ],
    );
  }
}

class _ListingGallery extends StatefulWidget {
  const _ListingGallery({super.key, required this.listing});

  final Listing listing;

  @override
  State<_ListingGallery> createState() => _ListingGalleryState();
}

class _ListingGalleryState extends State<_ListingGallery> {
  final _pages = PageController();
  int _current = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _move(int page) => unawaited(
    _pages.animateToPage(
      page,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final api = context.read<UpcxApi>();
    final ids = widget.listing.imageIds.isEmpty
        ? [widget.listing.imageId]
        : widget.listing.imageIds;
    return AspectRatio(
      aspectRatio: 3 / 2,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            allowImplicitScrolling: true,
            controller: _pages,
            itemCount: ids.length,
            onPageChanged: (page) => setState(() => _current = page),
            itemBuilder: (context, index) => Semantics(
              image: true,
              label: translate('Foto ${index + 1} de ${ids.length}'),
              // Whole, not cropped: this photo is how the buyer judges it.
              child: ColoredBox(
                color: upcxSand,
                child: ListingPhoto(
                  url: api.image(ids[index]),
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          if (ids.length > 1)
            Positioned(
              left: 4,
              right: 4,
              bottom: 4,
              child: Row(
                children: [
                  if (_current > 0)
                    _RoundButton(
                      icon: Icons.chevron_left,
                      tooltip: translate('Foto anterior'),
                      onPressed: () => _move(_current - 1),
                    )
                  else
                    const SizedBox.square(dimension: 48),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: upcxInk.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(upcxRadiusBadge),
                    ),
                    child: Text(
                      '${_current + 1}/${ids.length}',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                  const Spacer(),
                  if (_current < ids.length - 1)
                    _RoundButton(
                      icon: Icons.chevron_right,
                      tooltip: translate('Foto siguiente'),
                      onPressed: () => _move(_current + 1),
                    )
                  else
                    const SizedBox.square(dimension: 48),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.listing, required this.onOpen});

  final Listing listing;
  final Future<void> Function(String path) onOpen;

  @override
  Widget build(BuildContext context) {
    final isMine = context.select<SessionController, bool>(
      (session) => session.me?.id == listing.sellerId,
    );
    final notice = switch (listing.status) {
      'reserved' => 'Este aviso tiene un acuerdo en curso.',
      'sold' => 'Este aviso ya fue vendido.',
      'paused' => 'Su dueño pausó este aviso por ahora.',
      'withdrawn' => 'Su dueño retiró este aviso.',
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // In the catalog everything is available; only the rest is news.
            if (listing.status != 'available')
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: StatusChip(status: listing.status),
              ),
          ],
        ),
        Text(listing.title, style: displayStyle(size: 20)),
        const SizedBox(height: 4),
        UiText(formatPrice(listing.price), style: displayStyle(size: 24)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _InfoPill(icon: Icons.category_outlined, label: listing.typeLabel),
            _InfoPill(icon: Icons.place_outlined, label: listing.campus),
            _InfoPill(icon: Icons.sell_outlined, label: listing.category),
            if (listing.condition != null)
              _InfoPill(
                icon: Icons.inventory_2_outlined,
                label: listing.condition!,
              ),
            if (listing.continuous)
              const _InfoPill(icon: Icons.autorenew, label: 'Oferta continua'),
          ],
        ),
        if (notice != null) ...[
          const SizedBox(height: 12),
          _Notice(message: notice),
        ],
        if (listing.underReview == true) ...[
          const SizedBox(height: 12),
          const _Notice(
            message: 'Este aviso está en revisión. Sigue visible y disponible.',
          ),
        ],
        const SizedBox(height: 16),
        UiText('Descripción', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(listing.description),
        const SizedBox(height: 16),
        _SellerCard(listing: listing, onOpen: onOpen),
        if (!isMine && !listing.isWithdrawn) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => _report(context, listing),
              child: const UiText('Reportar aviso'),
            ),
          ),
        ],
      ],
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.listing,
    required this.isMine,
    required this.onOpen,
    this.contactInApp = false,
    this.onContacted,
  });

  final Listing listing;
  final bool isMine;
  final Future<void> Function(String path) onOpen;
  final bool contactInApp;
  final VoidCallback? onContacted;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: upcxLine)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: upcxGutter,
          vertical: 8,
        ),
        // Saving stays in the heart above; this bar has one job.
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              child: isMine
                  ? OutlinedButton(
                      onPressed: () => onOpen('/aviso/${listing.id}/editar'),
                      child: const UiText('Editar aviso'),
                    )
                  : FilledButton(
                      onPressed: listing.isAvailable
                          ? () => _contact(context)
                          : null,
                      child: UiText(
                        !listing.isAvailable
                            ? listingStatusLabel(listing.status)
                            : contactInApp
                            ? 'Escribir a ${firstName(listing.sellerName)} en UPC-X'
                            : 'Contactar a ${firstName(listing.sellerName)}',
                      ),
                    ),
            ),
            if (contactInApp && !isMine && listing.isAvailable)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: UiText(
                  'La conversación sigue aquí, dentro de UPC-X. Tu número no se comparte.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: upcxMuted),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  /// Opens (or creates) the thread with the seller and refreshes the inbox
  /// when the student comes back from it.
  Future<void> _contact(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final data = await context.read<UpcxApi>().call(
        '/listings/${listing.id}/contact',
        method: 'POST',
      );
      if (!context.mounted) {
        return;
      }
      final id = (data as Map)['id'] as String;
      onContacted?.call();
      await onOpen('/chats/$id');
      if (context.mounted) {
        unawaited(context.read<InboxController>().refresh());
      }
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: UiText(userMessage(error))));
    }
  }
}

class _SellerCard extends StatelessWidget {
  const _SellerCard({required this.listing, required this.onOpen});

  final Listing listing;
  final Future<void> Function(String path) onOpen;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(upcxRadiusCard),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => onOpen('/estudiantes/${listing.sellerId}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            InitialsAvatar(name: listing.sellerName, radius: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const UiText(
                    'Publicado por',
                    style: TextStyle(color: upcxMuted, fontSize: 12),
                  ),
                  Text(
                    listing.sellerName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (listing.sellerReviewCount > 0 ||
                      listing.sellerSalesCount > 0)
                    Row(
                      children: [
                        if (listing.sellerReviewCount > 0) ...[
                          const Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: upcxAmber,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            listing.sellerRating.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (listing.sellerSalesCount > 0)
                          UiText(
                            countLabel(
                              listing.sellerSalesCount,
                              'venta',
                              'ventas',
                            ),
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
            const Icon(Icons.chevron_right, color: upcxMuted),
          ],
        ),
      ),
    ),
  );
}

const reportReasons = <String, String>{
  'prohibited_item': 'Artículo prohibido',
  'misleading': 'Información engañosa',
  'suspected_fraud': 'Posible fraude',
  'offensive': 'Contenido ofensivo',
  'other': 'Otro',
};

Future<void> _report(BuildContext context, Listing listing) async {
  final sent = await showDialog<String>(
    context: context,
    builder: (dialogContext) => _ReportDialog(listing: listing),
  );
  if (sent != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: UiText(
          'Recibimos el reporte $sent. El aviso sigue disponible.',
        ),
      ),
    );
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.listing});

  final Listing listing;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _detail = TextEditingController();
  var _reason = 'misleading';
  var _sending = false;
  String? _error;

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final data = await context.read<UpcxApi>().call(
        '/listings/${widget.listing.id}/reports',
        method: 'POST',
        body: {
          'reason': _reason,
          if (_detail.text.trim().isNotEmpty) 'detail': _detail.text.trim(),
        },
      );
      if (mounted) Navigator.of(context).pop((data as Map)['id'] as String);
    } catch (caught) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = userMessage(caught);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const UiText('Reportar este aviso'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<String>(
          borderRadius: BorderRadius.circular(upcxRadiusControl),
          style: upcxFieldText,
          initialValue: _reason,
          decoration: localizedInputDecoration(
            context,
            contentPadding: upcxDropdownPadding,
            labelText: 'Motivo',
          ),
          items: [
            for (final entry in reportReasons.entries)
              DropdownMenuItem(value: entry.key, child: UiText(entry.value)),
          ],
          onChanged: _sending
              ? null
              : (value) => setState(() => _reason = value ?? _reason),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _detail,
          maxLength: 1000,
          minLines: 2,
          maxLines: 4,
          decoration: localizedInputDecoration(
            context,
            labelText: 'Detalle (opcional)',
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          UiText(_error!, style: const TextStyle(color: upcxGranate)),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: _sending ? null : () => Navigator.of(context).pop(),
        child: const UiText('Cancelar'),
      ),
      FilledButton(
        onPressed: _sending ? null : _send,
        child: UiText(_sending ? 'Enviando…' : 'Enviar reporte'),
      ),
    ],
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: upcxSand,
      borderRadius: BorderRadius.circular(upcxRadiusControl),
    ),
    child: UiText(message, style: const TextStyle(fontSize: 13)),
  );
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: upcxSand,
      borderRadius: BorderRadius.circular(upcxRadiusBadge),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: upcxMuted),
        const SizedBox(width: 4),
        UiText(
          label,
          style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12),
        ),
      ],
    ),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color = upcxInk,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: translate(tooltip),
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white,
      elevation: 2,
      shadowColor: Colors.black38,
      fixedSize: const Size.square(40),
      minimumSize: const Size.square(40),
      padding: EdgeInsets.zero,
      iconSize: 20,
    ),
    icon: Icon(icon, color: color),
  );
}

/// One visit to a listing: active time only while the app is on screen, and
/// the strongest outcome reached (contact over favorite over none).
class _Visit {
  String? id;
  String _outcome = 'none';
  final _active = Stopwatch();

  void start() {
    id = newEventId();
    _outcome = 'none';
    _active
      ..reset()
      ..start();
  }

  void pause() => _active.stop();

  void resume() {
    if (id != null) _active.start();
  }

  void mark(String outcome) {
    if (_outcome != 'contact') _outcome = outcome;
  }

  Map<String, Object> end() {
    _active.stop();
    final result = <String, Object>{
      'visit': id!,
      'outcome': _outcome,
      'active_seconds': _active.elapsed.inSeconds,
    };
    id = null;
    return result;
  }
}
