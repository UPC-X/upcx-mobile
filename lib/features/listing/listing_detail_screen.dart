import '../../core/l10n/locale_controller.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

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
  const ListingDetailScreen({super.key, required this.id});

  final String id;

  @override
  State<ListingDetailScreen> createState() => _ListingDetailScreenState();
}

class _ListingDetailScreenState extends State<ListingDetailScreen> {
  late Future<Listing> _listing;

  @override
  void initState() {
    super.initState();
    _listing = _fetch();
  }

  Future<Listing> _fetch() async {
    final data = await context.read<UpcxApi>().call('/listings/${widget.id}');
    return Listing.fromJson(Map<String, dynamic>.from(data as Map));
  }

  void _retry() {
    setState(() {
      _listing = _fetch();
    });
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/inicio');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: FutureBuilder<Listing>(
      future: _listing,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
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
        final listing = snapshot.data;
        if (listing == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return _DetailView(listing: listing, onBack: _back);
      },
    ),
  );
}

class _DetailView extends StatelessWidget {
  const _DetailView({required this.listing, required this.onBack});

  final Listing listing;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final api = context.read<UpcxApi>();
    final isSaved = context.select<SavedController, bool>(
      (saved) => saved.isSaved(listing.id, fallback: listing.isFavorite),
    );
    final isMine = context.select<SessionController, bool>(
      (session) => session.me?.id == listing.sellerId,
    );
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              SizedBox(
                height: 330,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ListingPhoto(url: api.image(listing.imageId)),
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            _RoundButton(
                              icon: Icons.arrow_back,
                              tooltip: translate('Volver'),
                              onPressed: onBack,
                            ),
                            const Spacer(),
                            _RoundButton(
                              icon: isSaved
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              tooltip: translate(
                                isSaved
                                    ? 'Quitar de guardados'
                                    : 'Guardar aviso',
                              ),
                              color: upcxGranate,
                              onPressed: () => toggleSaved(context, listing),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                child: _Content(listing: listing),
              ),
            ],
          ),
        ),
        _BottomBar(listing: listing, isSaved: isSaved, isMine: isMine),
      ],
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.listing});

  final Listing listing;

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
            StatusChip(status: listing.status),
            const Spacer(),
            UiText(
              listing.typeLabel,
              style: const TextStyle(
                color: upcxMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(listing.title, style: displayStyle(size: 26)),
        const SizedBox(height: 8),
        UiText(
          formatPrice(listing.price),
          style: displayStyle(size: 30, color: upcxGranate),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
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
          const SizedBox(height: 16),
          _Notice(message: notice),
        ],
        if (listing.underReview == true) ...[
          const SizedBox(height: 16),
          const _Notice(
            message: 'Este aviso está en revisión. Sigue visible y disponible.',
          ),
        ],
        const SizedBox(height: 24),
        UiText('Descripción', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(listing.description, style: const TextStyle(height: 1.5)),
        const SizedBox(height: 24),
        _SellerCard(listing: listing),
        const SizedBox(height: 16),
        const _TipBox(),
        if (!isMine && !listing.isWithdrawn) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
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
    required this.isSaved,
    required this.isMine,
  });

  final Listing listing;
  final bool isSaved;
  final bool isMine;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: upcxLine)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: isMine
            ? OutlinedButton(
                onPressed: () => context.push('/aviso/${listing.id}/editar'),
                child: const UiText('Editar aviso'),
              )
            : Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => toggleSaved(context, listing),
                      child: UiText(isSaved ? 'Guardado' : 'Guardar aviso'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: listing.isAvailable
                          ? () => _contact(context)
                          : null,
                      child: UiText(
                        listing.isAvailable
                            ? 'Contactar a ${firstName(listing.sellerName)}'
                            : listingStatusLabel(listing.status),
                      ),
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
      await context.push('/chats/$id');
      if (context.mounted) {
        unawaited(context.read<InboxController>().refresh());
      }
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: UiText(userMessage(error))));
    }
  }
}

class _SellerCard extends StatelessWidget {
  const _SellerCard({required this.listing});

  final Listing listing;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => context.push('/estudiantes/${listing.sellerId}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            InitialsAvatar(name: listing.sellerName),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    listing.sellerName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  const VerifiedPill(),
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

class _TipBox extends StatelessWidget {
  const _TipBox();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: upcxTealSoft,
      borderRadius: BorderRadius.circular(18),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.shield_outlined, color: upcxTeal),
        SizedBox(width: 12),
        Expanded(
          child: UiText(
            'Pacta siempre en zonas concurridas de la sede y paga al recibir el producto.',
            style: TextStyle(color: upcxInk, height: 1.4),
          ),
        ),
      ],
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
          initialValue: _reason,
          decoration: localizedInputDecoration(context, labelText: 'Motivo'),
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
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: upcxSand,
      borderRadius: BorderRadius.circular(14),
    ),
    child: UiText(message, style: const TextStyle(height: 1.4)),
  );
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: upcxSand,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: upcxMuted),
        const SizedBox(width: 6),
        UiText(
          label,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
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
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: translate(tooltip),
      onPressed: onPressed,
      icon: Icon(icon, color: color),
    ),
  );
}
