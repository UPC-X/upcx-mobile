import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/l10n/locale_controller.dart';
import '../../core/models/chat_models.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import 'chat_widgets.dart';
import 'deal_rules.dart';

/// The trade of a conversation, pinned under its header: the listing, where
/// the deal stands and the single next step. Everything rarer lives behind
/// its menu, so talking stays the main thing on the screen.
class TradeBar extends StatelessWidget {
  const TradeBar({
    super.key,
    required this.detail,
    required this.myId,
    required this.busy,
    required this.onOpenListing,
    required this.onPropose,
    required this.onAccept,
    required this.onDelivered,
    required this.onRate,
    required this.onDetails,
    this.imageUrl,
  });

  final ConversationDetail detail;
  final String myId;
  final bool busy;
  final String? imageUrl;
  final VoidCallback onOpenListing;

  /// Opens the form of the trade: a new one, or new terms for the open one.
  final VoidCallback onPropose;
  final VoidCallback onAccept;
  final VoidCallback onDelivered;
  final ValueChanged<int> onRate;

  /// Steps, cancelling, a no-show and the earlier trades of the thread.
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final deal = detail.deal;
    final buyer = detail.isBuyer(myId);
    final name = firstName(detail.counterpartName(myId));
    final (status, tone) = _status(deal, buyer, name);
    final actions = _actions(deal, buyer);
    // Before any trade the only step sits next to the listing, so the thread
    // keeps the screen.
    final inline = deal == null && actions.length == 1;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(upcxRadiusCard),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(upcxRadiusControl),
                    onTap: onOpenListing,
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            upcxRadiusControl,
                          ),
                          child: SizedBox.square(
                            dimension: 44,
                            child: imageUrl == null
                                ? const ColoredBox(
                                    color: upcxSand,
                                    child: Icon(
                                      Icons.sell_outlined,
                                      color: upcxMuted,
                                    ),
                                  )
                                : ListingPhoto(url: imageUrl!),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                detail.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              UiText(
                                status ?? formatPrice(detail.price),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: status == null ? upcxInk : tone,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (inline)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, right: 4),
                    child: actions.single,
                  )
                else if (deal != null)
                  IconButton(
                    tooltip: translate('Detalle del trato'),
                    onPressed: onDetails,
                    icon: const Icon(Icons.more_horiz),
                  )
                else
                  const SizedBox(width: 4),
              ],
            ),
            if (deal != null && deal.isOpen)
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 6, 4, 0),
                child: Text(
                  dealSummary(deal),
                  style: const TextStyle(fontSize: 13, height: 1.4),
                ),
              ),
            if (deal != null && deal.isProposed && detail.contactClosed)
              const Padding(
                padding: EdgeInsets.fromLTRB(2, 6, 4, 0),
                child: UiText(
                  closedDealText,
                  style: TextStyle(color: upcxMuted, fontSize: 13),
                ),
              ),
            if (actions.isNotEmpty && !inline)
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 8, 4, 0),
                child: Row(
                  children: [
                    for (final (index, action) in actions.indexed) ...[
                      if (index > 0) const SizedBox(width: 8),
                      Expanded(child: action),
                    ],
                  ],
                ),
              ),
            if (deal != null && deal.isCompleted && !deal.reviewedBy(myId))
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var star = 1; star <= 5; star++)
                    IconButton(
                      tooltip: translate(
                        countLabel(star, 'estrella', 'estrellas'),
                      ),
                      onPressed: busy ? null : () => onRate(star),
                      icon: const Icon(
                        Icons.star_border,
                        color: upcxAmber,
                        size: 30,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// One line on where the trade stands, and its colour; null before any.
  (String?, Color) _status(Deal? deal, bool buyer, String name) {
    if (deal == null) return (null, upcxInk);
    if (deal.isCompleted) {
      return (
        deal.reviewedBy(myId)
            ? 'Trato cerrado'
            : 'Trato cerrado · califica a $name',
        upcxTeal,
      );
    }
    if (!deal.isOpen) return (dealOutcome(deal), upcxMuted);
    if (deal.isProposed) {
      return deal.awaitsAcceptanceFrom(buyer: buyer)
          ? ('$name propone un trato', upcxGranate)
          : ('Propuesta enviada · esperando a $name', upcxMuted);
    }
    final mine = deal.confirmedBy(buyer: buyer);
    final theirs = deal.confirmedBy(buyer: !buyer);
    if (mine && !theirs) return ('Esperando que $name confirme', upcxMuted);
    if (theirs && !mine) return ('$name ya confirmó la entrega', upcxGranate);
    return (
      deal.holdsReservation
          ? 'Trato acordado · aviso apartado'
          : 'Trato acordado',
      upcxTeal,
    );
  }

  List<Widget> _actions(Deal? deal, bool buyer) {
    // Two of them share the width of a small phone on one line each.
    const dense = Size(64, 40);
    const tight = EdgeInsets.symmetric(horizontal: 8);
    Widget primary(String label, VoidCallback? onPressed) => FilledButton(
      style: FilledButton.styleFrom(minimumSize: dense, padding: tight),
      onPressed: busy ? null : onPressed,
      child: UiText(label),
    );
    Widget secondary(String label, VoidCallback? onPressed) => OutlinedButton(
      style: OutlinedButton.styleFrom(minimumSize: dense, padding: tight),
      onPressed: busy ? null : onPressed,
      child: UiText(label),
    );
    if (deal == null || !deal.isOpen) {
      if (!detail.canPropose) return const [];
      // A sold single item has nothing left to trade.
      if (deal != null && deal.isCompleted && !detail.continuous) {
        return const [];
      }
      return [
        primary(deal == null ? 'Cerrar trato' : 'Nuevo trato', onPropose),
      ];
    }
    if (deal.isProposed) {
      if (deal.awaitsAcceptanceFrom(buyer: buyer)) {
        return [
          primary(
            'Aceptar',
            detail.canAccept(myId, DateTime.now()) ? onAccept : null,
          ),
          secondary(
            'Proponer cambios',
            detail.canReschedule ? onPropose : null,
          ),
        ];
      }
      return [
        secondary('Cambiar propuesta', detail.canReschedule ? onPropose : null),
      ];
    }
    return [
      if (!deal.confirmedBy(buyer: buyer))
        primary('Ya se entregó', onDelivered),
      if (detail.canReschedule)
        secondary(
          deal.meetingAt == null ? 'Cambiar trato' : 'Reprogramar',
          onPropose,
        ),
    ];
  }
}

/// Stars and an optional comment for a finished trade. Pops both, or null
/// when closed without sending.
class ReviewSheet extends StatefulWidget {
  const ReviewSheet({super.key, required this.rating, required this.name});

  final int rating;
  final String name;

  @override
  State<ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<ReviewSheet> {
  final _comment = TextEditingController();
  late int _rating = widget.rating;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      upcxGutter,
      0,
      upcxGutter,
      16 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiText(
          'Califica a ${widget.name}',
          textAlign: TextAlign.center,
          style: displayStyle(size: 18),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var star = 1; star <= 5; star++)
              IconButton(
                tooltip: translate(countLabel(star, 'estrella', 'estrellas')),
                onPressed: () => setState(() => _rating = star),
                icon: Icon(
                  star <= _rating ? Icons.star : Icons.star_border,
                  color: upcxAmber,
                  size: 34,
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _comment,
          maxLines: 3,
          maxLength: commentLimit,
          textCapitalization: TextCapitalization.sentences,
          decoration: localizedInputDecoration(
            context,
            hintText: 'Cuenta cómo fue el encuentro (opcional)',
            fillColor: upcxCream,
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () =>
              Navigator.of(context).pop((_rating, _comment.text.trim())),
          child: const UiText('Enviar reseña'),
        ),
      ],
    ),
  );
}

final _phone = RegExp(r'(?<!\d)9(?:[\s.\-]?\d){8}(?!\d)');

/// Whether [text] carries what looks like a Peruvian mobile number.
bool mentionsPhone(String text) => _phone.hasMatch(text);

/// Shown under a message with a phone number: it forbids nothing, it only
/// says what is left behind when the trade moves elsewhere.
class OutsideNote extends StatelessWidget {
  const OutsideNote({super.key, required this.mine});

  final bool mine;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.76,
        ),
        child: const UiText(
          'Fuera de UPC-X no hay reseñas, apartado ni reportes.',
          style: TextStyle(color: upcxMuted, fontSize: 12),
        ),
      ),
    ),
  );
}
