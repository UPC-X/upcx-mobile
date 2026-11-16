import '../../core/l10n/locale_controller.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/models/chat_models.dart';
import '../../core/session/session_controller.dart';
import '../../core/session/summary_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import 'chat_widgets.dart';
import 'conversation_controller.dart';
import 'deal_rules.dart';

/// Confirms the handover, cancels the deal or reports a no-show, and leaves
/// the review (M-13). [dealId] opens an earlier deal of the thread, to review
/// a past purchase.
class ClosureScreen extends StatefulWidget {
  const ClosureScreen({super.key, required this.conversationId, this.dealId});

  final String conversationId;
  final String? dealId;

  @override
  State<ClosureScreen> createState() => _ClosureScreenState();
}

class _ClosureScreenState extends State<ClosureScreen>
    with WidgetsBindingObserver {
  late final ConversationController _controller;
  final _comment = TextEditingController();
  int _rating = 0;
  String? _error;

  /// Time alone opens the no-show report and closes acceptance.
  Timer? _clock;

  String get _base => '/chats/${widget.conversationId}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = ConversationController(
      api: context.read<UpcxApi>(),
      conversationId: widget.conversationId,
      myId: context.read<SessionController>().me?.id ?? '',
      onMarkedRead: context.read<SummaryController?>()?.refreshAfterChange,
    )..addListener(_onChanged);
    _controller.load();
    _clock = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refreshVisible(),
    );
  }

  void _refreshVisible() {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    unawaited(_controller.refresh());
    _onChanged();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshVisible();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    _comment.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _run(String path, Map<String, dynamic> body) async {
    setState(() => _error = null);
    final error = await _controller.act(path, body: body);
    if (mounted) {
      setState(() => _error = error);
    }
  }

  Future<void> _confirmCancel(Deal deal) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const TextPromptDialog(
        title: '¿Cancelar el acuerdo?',
        message:
            'Si este acuerdo reservó el aviso, su cancelación liberará la '
            'reserva. Después podrán proponer otro encuentro en esta '
            'conversación.',
        label: 'Motivo (opcional)',
        helper: 'La otra persona lo verá en los pasos del acuerdo.',
        maxLength: reasonLimit,
        confirmLabel: 'Cancelar acuerdo',
      ),
    );
    if (reason != null) {
      await _run('/deal/cancel', {
        'dealId': deal.id,
        if (reason.isNotEmpty) 'reason': reason,
      });
    }
  }

  Future<void> _confirmDelivery(Deal deal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const UiText('¿Confirmar la entrega?'),
        content: const UiText(
          'Confirma solo si la entrega ya ocurrió. Esta confirmación no se '
          'puede deshacer. La operación se completará cuando ambos confirmen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const UiText('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const UiText('Confirmar entrega'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _run('/deal/confirm', {'dealId': deal.id});
    }
  }

  Future<void> _confirmNoShow(Deal deal, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const UiText('¿Declarar inasistencia?'),
        content: UiText(
          'Declaras que $name no llegó al encuentro. El acuerdo se cerrará, se '
          'liberará la reserva y la declaración se mostrará en su perfil '
          'público. Úsalo solo si esperaste en el punto acordado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const UiText('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const UiText('Declarar inasistencia'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _run('/deal/no-show', {'dealId': deal.id});
    }
  }

  Future<void> _sendReview(Deal deal) async {
    final text = _comment.text.trim();
    if (_rating < 1) {
      return setState(
        () => _error = 'Elige una calificación de 1 a 5 estrellas.',
      );
    }
    if (text.length > commentLimit) {
      return setState(
        () => _error = 'El comentario no puede superar 1000 caracteres.',
      );
    }
    await _run('/reviews', {
      'dealId': deal.id,
      'rating': _rating,
      if (text.isNotEmpty) 'comment': text,
    });
  }

  /// Opens a child screen and reads the thread again when it closes, since a
  /// past deal may have been reviewed there.
  void _open(String path) {
    unawaited(
      context.push<void>('$_base$path').then((_) => _controller.refresh()),
    );
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(_base);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, upcxGutter, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: translate('Volver'),
                  onPressed: _close,
                  icon: const Icon(Icons.arrow_back),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: UiText(
                    'Detalle del trato',
                    style: displayStyle(size: 18),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _body(_controller.detail)),
        ],
      ),
    ),
  );

  Widget _body(ConversationDetail? detail) {
    if (detail == null) {
      if (_controller.loading) {
        return const Center(child: CircularProgressIndicator());
      }
      return Center(
        child: StateMessage(
          icon: Icons.cloud_off_outlined,
          title: 'No pudimos abrir el cierre',
          message: _controller.error ?? 'Inténtalo de nuevo.',
          actionLabel: 'Reintentar',
          onAction: _controller.load,
        ),
      );
    }
    final deal = detail.dealById(widget.dealId);
    if (deal == null) {
      return const Padding(
        padding: EdgeInsets.all(upcxGutter),
        child: InfoPanel(
          icon: Icons.event_outlined,
          title: 'Aún no hay encuentro',
          body: 'Primero acuerden el lugar, la fecha y la hora.',
        ),
      );
    }
    final me = _controller.myId;
    final buyer = detail.isBuyer(me);
    final name = detail.counterpartName(me);
    final now = DateTime.now();
    final previous = deal.id != detail.deal?.id;
    final reason = deal.lastEvent('cancelled')?.reason;
    final noShowFrom = deal.noShowFrom;
    final acting = _controller.acting;
    String nameOf(String id) => id == me
        ? translate('ti')
        : id == detail.buyerId
        ? detail.buyerName
        : id == detail.sellerId
        ? detail.sellerName
        : translate('un participante');
    return ListView(
      padding: const EdgeInsets.fromLTRB(upcxGutter, 4, upcxGutter, 24),
      children: [
        if (previous) ...[
          InfoPanel(
            icon: Icons.history,
            title: 'Acuerdo anterior',
            body:
                'Estás viendo el acuerdo del encuentro del '
                '${formatDate(deal.meetingAt)}.',
            tone: upcxMuted,
            background: upcxSand,
            children: [
              OutlinedButton(
                onPressed: _close,
                child: const UiText('Ver el acuerdo actual'),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        InfoPanel(
          icon: deal.isCompleted
              ? Icons.check_circle_outline
              : deal.isUnsuccessful
              ? Icons.event_busy_outlined
              : Icons.event_available_outlined,
          title: dealStatusTitle(deal.status),
          body: [
            dealSummary(deal),
            ?expiryText(deal),
            if (reason != null && reason.isNotEmpty) 'Motivo: $reason',
          ].join('\n'),
          tone: deal.isUnsuccessful ? upcxMuted : upcxTeal,
          background: deal.isUnsuccessful ? upcxSand : upcxTealSoft,
        ),
        // Once completed, the panel above and the steps below already say
        // that both confirmed.
        if (deal.isAgreed) ...[
          const SizedBox(height: 12),
          _Card(
            children: [
              const _SectionTitle('Confirmación de la entrega'),
              _CheckRow(
                label: translate('Tú'),
                done: deal.confirmedBy(buyer: buyer),
              ),
              _CheckRow(
                label: name,
                done: deal.confirmedBy(buyer: !buyer),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        if (!previous && detail.canAccept(me, now))
          FilledButton(
            onPressed: acting
                ? null
                : () => _run('/deal/accept', {
                    'dealId': deal.id,
                    'revision': deal.revision,
                  }),
            child: const UiText('Aceptar encuentro'),
          ),
        if (!previous && deal.isAgreed && !deal.confirmedBy(buyer: buyer))
          FilledButton(
            onPressed: acting ? null : () => _confirmDelivery(deal),
            child: const UiText('Confirmar entrega'),
          ),
        if (!previous && noShowFrom != null) ...[
          const SizedBox(height: 12),
          if (deal.canReportNoShow(now))
            OutlinedButton(
              onPressed: acting ? null : () => _confirmNoShow(deal, name),
              child: const UiText('Declarar inasistencia'),
            )
          else
            UiText(
              'Si $name no llega, podrás declarar la inasistencia desde el '
              '${formatDate(noShowFrom)} a las ${formatClock(noShowFrom)}.',
              style: const TextStyle(color: upcxMuted, height: 1.4),
            ),
        ],
        if (!previous && deal.isOpen) ...[
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: acting ? null : () => _confirmCancel(deal),
            style: OutlinedButton.styleFrom(
              foregroundColor: upcxGranateDeep,
              side: const BorderSide(color: upcxGranateDeep),
            ),
            child: const UiText('Cancelar acuerdo'),
          ),
        ],
        if (deal.isCompleted && !deal.reviewedBy(me))
          _Card(children: [_reviewForm(deal)]),
        if (deal.isCompleted && deal.reviewedBy(me))
          const InfoPanel(
            icon: Icons.star_outline,
            title: 'Reseña enviada',
            body: 'Gracias. Tu reseña ya aparece en el perfil de la otra persona.',
          ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          UiText(
            _error!,
            style: const TextStyle(color: upcxGranateDeep, height: 1.4),
          ),
        ],
        if (deal.events.isNotEmpty) ...[
          const SizedBox(height: 16),
          _Card(
            children: [
              const _SectionTitle('Pasos del acuerdo'),
              for (final (index, event) in deal.events.indexed)
                _StepRow(
                  label: dealEventLabel(event, nameOf),
                  when: event.createdAt,
                  reason: event.reason,
                  type: event.type,
                  last: index == deal.events.length - 1,
                ),
            ],
          ),
        ],
        if (!previous && detail.previousDeals.isNotEmpty) ...[
          const SizedBox(height: 24),
          const _SectionTitle('Acuerdos anteriores'),
          const UiText(
            'Cada acuerdo cerrado conserva sus pasos, evidencias y reseñas.',
            style: TextStyle(color: upcxMuted, height: 1.4),
          ),
          const SizedBox(height: 12),
          for (final past in detail.previousDeals)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _PastDeal(
                deal: past,
                reviewable: past.isCompleted && !past.reviewedBy(me),
                onCloseout: () => _open('/cierre?acuerdo=${past.id}'),
                onEvidences: () => _open('/comprobante?acuerdo=${past.id}'),
              ),
            ),
        ],
      ],
    );
  }

  Widget _reviewForm(Deal deal) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const UiText(
        'Califica la entrega',
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
      const SizedBox(height: 4),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var star = 1; star <= 5; star++)
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              tooltip: translate(countLabel(star, 'estrella', 'estrellas')),
              onPressed: () => setState(() => _rating = star),
              icon: Icon(
                star <= _rating ? Icons.star : Icons.star_border,
                color: star <= _rating ? upcxAmber : upcxMuted,
                size: 32,
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _comment,
        maxLines: 4,
        maxLength: commentLimit,
        decoration: localizedInputDecoration(
          context,
          hintText: 'Cuenta cómo fue el encuentro (opcional)',
          fillColor: upcxCream,
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: _controller.acting ? null : () => _sendReview(deal),
        child: const UiText('Enviar reseña'),
      ),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: UiText(
      text,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
    ),
  );
}

/// A white panel that groups one block of the closure.
class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(upcxRadiusCard),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// One step of the deal on a timeline: a mark, the line to the next step and
/// what happened.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.label,
    required this.when,
    required this.type,
    required this.last,
    this.reason,
  });

  final String label;
  final DateTime when;
  final String type;
  final bool last;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final (icon, tone, background) = switch (type) {
      'confirmed' => (Icons.check, upcxTeal, upcxTealSoft),
      'accepted' => (Icons.handshake_outlined, upcxTeal, upcxTealSoft),
      'cancelled' ||
      'expired' ||
      'no_show_reported' => (Icons.close, upcxGranateDeep, upcxRose),
      'revised' => (Icons.edit_calendar_outlined, upcxMuted, upcxSand),
      _ => (Icons.event_outlined, upcxMuted, upcxSand),
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: background,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 16, color: tone),
              ),
              if (!last)
                const Expanded(child: VerticalDivider(width: 2, thickness: 2)),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 3, bottom: last ? 4 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UiText(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  UiText(
                    '${formatShortDate(when)}, ${formatClock(when)}',
                    style: const TextStyle(color: upcxMuted, fontSize: 12),
                  ),
                  if (reason != null && reason!.isNotEmpty)
                    UiText(
                      'Motivo: $reason',
                      style: const TextStyle(color: upcxMuted, height: 1.4),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A closed deal of the thread, with links to its closure and its receipts.
class _PastDeal extends StatelessWidget {
  const _PastDeal({
    required this.deal,
    required this.reviewable,
    required this.onCloseout,
    required this.onEvidences,
  });

  final Deal deal;
  final bool reviewable;
  final VoidCallback onCloseout;
  final VoidCallback onEvidences;

  @override
  Widget build(BuildContext context) {
    final reason = deal.lastEvent('cancelled')?.reason;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(upcxRadiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiText(
            dealOutcome(deal),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(dealSummary(deal), style: const TextStyle(height: 1.4)),
          if (reason != null && reason.isNotEmpty)
            UiText(
              'Motivo: $reason',
              style: const TextStyle(color: upcxMuted, height: 1.4),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: onCloseout,
                child: UiText(
                  reviewable ? 'Reseñar esta entrega' : 'Ver entrega y reseñas',
                ),
              ),
              TextButton(
                onPressed: onEvidences,
                child: const UiText('Ver evidencias'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.label, required this.done});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Icon(
          done ? Icons.check_circle : Icons.radio_button_unchecked,
          color: done ? upcxTeal : upcxMuted,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: UiText(
            done ? '$label: entrega confirmada' : '$label: pendiente',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
