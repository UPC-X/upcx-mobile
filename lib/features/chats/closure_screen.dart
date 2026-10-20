import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/models/chat_models.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import 'chat_widgets.dart';
import 'conversation_controller.dart';

/// Confirms the handover, cancels the deal and leaves the review (M-13).
class ClosureScreen extends StatefulWidget {
  const ClosureScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  State<ClosureScreen> createState() => _ClosureScreenState();
}

class _ClosureScreenState extends State<ClosureScreen> {
  late final ConversationController _controller;
  final _comment = TextEditingController();
  int _rating = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = ConversationController(
      api: context.read<UpcxApi>(),
      conversationId: widget.conversationId,
      myId: context.read<SessionController>().me?.id ?? '',
    )..addListener(_onChanged);
    _controller.load();
  }

  @override
  void dispose() {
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

  Future<void> _run(
    String path, {
    String method = 'POST',
    Map<String, dynamic>? body,
  }) async {
    setState(() => _error = null);
    final error = await _controller.act(path, method: method, body: body);
    if (mounted) {
      setState(() => _error = error);
    }
  }

  Future<void> _confirmCancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Cancelar el acuerdo?'),
        content: const Text(
          'El encuentro quedará cancelado. Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cancelar acuerdo'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _run('/deal/cancel');
    }
  }

  Future<void> _sendReview() async {
    final text = _comment.text.trim();
    if (_rating < 1) {
      return setState(
        () => _error = 'Elige una calificación de 1 a 5 estrellas.',
      );
    }
    if (text.isEmpty) {
      return setState(() => _error = 'Escribe un comentario para tu reseña.');
    }
    if (text.length > 1000) {
      return setState(
        () => _error = 'El comentario no puede superar 1000 caracteres.',
      );
    }
    await _run('/reviews', body: {'rating': _rating, 'comment': text});
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/chats/${widget.conversationId}');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 20, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Volver',
                  onPressed: _close,
                  icon: const Icon(Icons.arrow_back),
                ),
                const SizedBox(width: 4),
                Text('Gestionar cierre', style: displayStyle(size: 22)),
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
    final deal = detail.deal;
    if (deal == null) {
      return const Padding(
        padding: EdgeInsets.all(20),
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
    final proposedByOther = deal.isProposed && deal.proposerId != me;
    final canConfirm = deal.isAgreed && !deal.confirmedBy(buyer: buyer);
    final reviewed = detail.hasReviewBy(me);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        InfoPanel(
          icon: deal.isCompleted
              ? Icons.check_circle_outline
              : deal.isCancelled
              ? Icons.event_busy_outlined
              : Icons.event_available_outlined,
          title: switch (deal.status) {
            'proposed' => 'Pendiente de aceptar',
            'agreed' => 'Encuentro acordado',
            'completed' => 'Entrega completada',
            _ => 'Acuerdo cancelado',
          },
          body: dealSummary(deal),
          tone: deal.isCancelled ? upcxMuted : upcxTeal,
          background: deal.isCancelled ? upcxSand : upcxTealSoft,
        ),
        if (deal.isAgreed || deal.isCompleted) ...[
          const SizedBox(height: 16),
          _CheckRow(
            label: 'Tú',
            done: deal.confirmedBy(buyer: buyer),
          ),
          _CheckRow(
            label: name,
            done: deal.confirmedBy(buyer: !buyer),
          ),
        ],
        const SizedBox(height: 24),
        if (proposedByOther)
          FilledButton(
            onPressed: _controller.acting ? null : () => _run('/deal/accept'),
            child: const Text('Aceptar encuentro'),
          ),
        if (canConfirm)
          FilledButton(
            onPressed: _controller.acting ? null : () => _run('/deal/confirm'),
            child: const Text('Confirmar entrega'),
          ),
        if (deal.isOpen) ...[
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _controller.acting ? null : _confirmCancel,
            style: OutlinedButton.styleFrom(
              foregroundColor: upcxGranateDeep,
              side: const BorderSide(color: upcxGranateDeep),
            ),
            child: const Text('Cancelar acuerdo'),
          ),
        ],
        if (deal.isCompleted && !reviewed) _reviewForm(),
        if (deal.isCompleted && reviewed)
          const InfoPanel(
            icon: Icons.star_outline,
            title: 'Reseña enviada',
            body: 'Gracias. Tu reseña ya aparece en el perfil de la otra persona.',
          ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(
            _error!,
            style: const TextStyle(color: upcxGranateDeep, height: 1.4),
          ),
        ],
      ],
    );
  }

  Widget _reviewForm() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Califica la entrega',
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          for (var star = 1; star <= 5; star++)
            IconButton(
              tooltip: '$star estrellas',
              onPressed: () => setState(() => _rating = star),
              icon: Icon(
                star <= _rating ? Icons.star : Icons.star_border,
                color: upcxGranate,
                size: 34,
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _comment,
        maxLines: 4,
        maxLength: 1000,
        decoration: const InputDecoration(
          hintText: 'Cuenta cómo fue el encuentro',
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: _controller.acting ? null : _sendReview,
        child: const Text('Enviar reseña'),
      ),
    ],
  );
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.label, required this.done});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Icon(
          done ? Icons.check_circle : Icons.radio_button_unchecked,
          color: done ? upcxTeal : upcxMuted,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            done ? '$label: entrega confirmada' : '$label: pendiente',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
