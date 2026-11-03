import '../../core/l10n/locale_controller.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/models/chat_models.dart';
import '../../core/session/session_controller.dart';
import '../../core/session/summary_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import '../profile/edit_profile_screen.dart';
import '../safety/student_safety_dialog.dart';
import 'chat_widgets.dart';
import 'conversation_controller.dart';
import 'deal_rules.dart';

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({super.key, required this.id});

  final String id;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen>
    with WidgetsBindingObserver {
  late final UpcxApi _api;
  late final ConversationController _controller;
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  Timer? _poll;
  String? _imageUrl;
  int _shownMessages = 0;
  String? _sendError;

  String get _base => '/chats/${widget.id}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _api = context.read<UpcxApi>();
    _controller = ConversationController(
      api: _api,
      conversationId: widget.id,
      myId: context.read<SessionController>().me?.id ?? '',
      onMarkedRead: context.read<SummaryController>().refreshAfterChange,
    )..addListener(_onChanged);
    unawaited(
      _controller.load().then((_) {
        if (mounted) {
          _startPolling();
        }
      }),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopPolling();
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The poll runs only while the app is in the foreground.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      unawaited(_controller.refresh());
    } else {
      _stopPolling();
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer(_controller.pollInterval, () async {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent == true) {
        await _controller.refresh();
      }
      if (mounted && _poll != null) _startPolling();
    });
  }

  void _stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  void _onChanged() {
    if (!mounted) {
      return;
    }
    final detail = _controller.detail;
    if (detail?.listingPhotoId != null) {
      _imageUrl = _api.image(detail!.listingPhotoId!, thumb: true);
    }
    final count = detail?.messages.length ?? 0;
    if (count > _shownMessages) {
      _scrollToEnd();
    }
    _shownMessages = count;
    setState(() {});
  }

  void _scrollToEnd([int attempts = 8]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      final distance = end - _scroll.position.pixels;
      if (distance <= 0) return;
      if (distance < 400) {
        unawaited(
          _scroll.animateTo(
            end,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          ),
        );
        return;
      }
      // The list builds its rows lazily, so the end is only an estimate until
      // the last ones exist. A long chat needs a few steps to really arrive.
      _scroll.jumpTo(end);
      if (attempts > 1) _scrollToEnd(attempts - 1);
    });
  }

  Future<void> _send() async {
    final draft = _composer.text;
    final text = draft.trim();
    if (text.isEmpty || _controller.sending) {
      return;
    }
    final error = await _controller.send(text);
    if (!mounted) {
      return;
    }
    // After a long silence the next poll could be 30 s away, and an answer is likely now.
    if (_poll != null) _startPolling();
    setState(() {
      _sendError = error;
      if (error == null && _composer.text == draft) {
        _composer.clear();
      }
    });
  }

  /// Runs a deal step inline; errors go to a snackbar.
  Future<void> _act(String path, Map<String, dynamic> body) async {
    final error = await _controller.act(path, body: body);
    if (mounted && error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: UiText(error)));
    }
  }

  /// Opens a child screen and refreshes the thread when it closes.
  void _open(String path) {
    unawaited(_push('$_base$path'));
  }

  Future<void> _push(String path) async {
    await context.push<void>(path);
    if (mounted) await _controller.refresh();
  }

  void _openSafety(ConversationDetail detail, {String? messageId}) {
    final me = _controller.myId;
    unawaited(
      showStudentSafety(
        context,
        studentId: detail.isBuyer(me) ? detail.sellerId : detail.buyerId,
        name: detail.counterpartName(me),
        blocked: detail.blockedByMe,
        conversationId: detail.id,
        messageId: messageId,
        onBlockChanged: (_) => unawaited(_controller.refresh()),
      ),
    );
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/chats');
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _controller.detail;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _Header(
              name: detail == null
                  ? 'Chat'
                  : detail.counterpartName(_controller.myId),
              onBack: _back,
              onSafety: detail == null ? null : () => _openSafety(detail),
              onProfile: detail == null
                  ? null
                  : () => _push(
                      '/estudiantes/${detail.isBuyer(_controller.myId) ? detail.sellerId : detail.buyerId}',
                    ),
            ),
            Expanded(child: _body(detail)),
            if (detail != null)
              SafeArea(
                top: false,
                child: detail.contactClosed
                    ? _closedBar(detail)
                    : _composerBar(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _body(ConversationDetail? detail) {
    if (detail == null) {
      if (_controller.loading) {
        return const Center(child: CircularProgressIndicator());
      }
      return Center(
        child: StateMessage(
          icon: Icons.cloud_off_outlined,
          title: 'No pudimos abrir la conversación',
          message: _controller.error ?? 'Inténtalo de nuevo.',
          actionLabel: 'Reintentar',
          onAction: _controller.load,
        ),
      );
    }
    final me = _controller.myId;
    final messages = detail.messages;
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(upcxGutter, 4, upcxGutter, 12),
      itemCount: messages.length + 4,
      itemBuilder: (context, index) {
        if (index == 0) {
          return ListingHeader(
            title: detail.title,
            price: detail.price,
            campus: detail.campus,
            imageUrl: _imageUrl,
            onTap: () => _push('/aviso/${detail.listingId}'),
          );
        }
        if (index == 1) {
          return Column(
            children: [
              const CampusNotice(),
              if (messages.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: UiText(
                      'Aún no hay mensajes. Saluda para empezar.',
                      style: TextStyle(color: upcxMuted),
                    ),
                  ),
                ),
            ],
          );
        }
        if (index == messages.length + 2) {
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _dealPanel(detail),
          );
        }
        if (index == messages.length + 3) {
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _actions(detail),
          );
        }
        final i = index - 2;
        final message = messages[i];
        return Column(
          children: [
            if (i == 0 ||
                dayTitle(messages[i - 1].createdAt) !=
                    dayTitle(message.createdAt))
              DayDivider(label: dayTitle(message.createdAt)),
            MessageBubble(
              message: message,
              mine: message.senderId == me,
              onReport: message.senderId == me
                  ? null
                  : () => _openSafety(detail, messageId: message.id),
            ),
          ],
        );
      },
    );
  }

  Widget _dealPanel(ConversationDetail detail) {
    final deal = detail.deal;
    final me = _controller.myId;
    final name = detail.counterpartName(me);
    if (deal == null) {
      return const InfoPanel(
        icon: Icons.event_outlined,
        title: 'Coordinen su encuentro',
        body: 'Elijan lugar, fecha y hora para la entrega.',
      );
    }
    if (!deal.isOpen) {
      final reason = deal.lastEvent('cancelled')?.reason;
      final next = nextStepText(detail);
      return InfoPanel(
        icon: deal.isCompleted
            ? Icons.check_circle_outline
            : Icons.event_busy_outlined,
        title: dealStatusTitle(deal.status),
        body: [
          deal.isCompleted
              ? dealSummary(deal)
              : deal.isNoShow
              ? 'El encuentro no se concretó.'
              : expiryText(deal) ?? 'Este encuentro ya no está vigente.',
          if (reason != null && reason.isNotEmpty) 'Motivo: $reason',
          ?next,
        ].join('\n'),
        tone: deal.isCompleted ? upcxTeal : upcxMuted,
        background: deal.isCompleted ? upcxTealSoft : upcxSand,
      );
    }
    if (deal.awaitsAcceptanceFrom(buyer: detail.isBuyer(me))) {
      final canAccept = detail.canAccept(me, DateTime.now());
      final blocker = detail.contactClosed
          ? closedDealText
          : deal.meetingAt.isAfter(DateTime.now())
          ? 'El aviso ya no está disponible para aceptar este encuentro.'
          : 'La fecha del encuentro ya pasó. Reprográmalo o cancélalo.';
      return InfoPanel(
        icon: Icons.event_available_outlined,
        title: '$name propone un encuentro',
        body: canAccept ? dealSummary(deal) : '${dealSummary(deal)}\n$blocker',
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: _controller.acting || !canAccept
                      ? null
                      : () => _act('/deal/accept', {
                          'dealId': deal.id,
                          'revision': deal.revision,
                        }),
                  child: const UiText('Aceptar'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: _controller.acting || !detail.canReschedule
                      ? null
                      : () => _open('/acuerdo'),
                  child: const UiText('Proponer cambios'),
                ),
              ),
            ],
          ),
        ],
      );
    }
    if (deal.isProposed) {
      return InfoPanel(
        icon: Icons.schedule,
        title: 'Propuesta enviada',
        body: detail.contactClosed
            ? '${dealSummary(deal)}\n$closedDealText'
            : '${dealSummary(deal)}\nEsperando que $name acepte.',
        tone: upcxGranateDeep,
        background: upcxRose,
      );
    }
    final mine = deal.confirmedBy(buyer: detail.isBuyer(me));
    final theirs = deal.confirmedBy(buyer: !detail.isBuyer(me));
    return InfoPanel(
      icon: Icons.event_available,
      title: 'Encuentro acordado',
      body: dealSummary(deal),
      children: [
        if (detail.continuous || deal.holdsReservation) ...[
          UiText(
            detail.continuous
                ? 'Oferta continua: este acuerdo no reserva el aviso.'
                : 'El aviso está reservado para este encuentro.',
            style: const TextStyle(color: upcxMuted, fontSize: 13),
          ),
          const SizedBox(height: 4),
        ],
        UiText(
          'Confirmaciones: ${translate(mine ? 'tú ✓' : 'tú pendiente')} · '
          '${theirs ? '$name ✓' : '$name ${translate('pendiente')}'}',
          style: const TextStyle(color: upcxMuted, fontSize: 13),
        ),
      ],
    );
  }

  Widget _actions(ConversationDetail detail) {
    final deal = detail.deal;
    final open = deal != null && deal.isOpen;
    final awaitingAcceptance =
        deal?.awaitsAcceptanceFrom(buyer: detail.isBuyer(_controller.myId)) ??
        false;
    final canAgree = open ? detail.canReschedule : detail.canPropose;
    final agreeLabel = deal == null
        ? 'Acordar encuentro'
        : !open
        ? 'Nuevo encuentro'
        : deal.isAgreed
        ? 'Reprogramar'
        : 'Editar propuesta';
    // Both actions share one line on a phone.
    final compact = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 13),
    );
    return Column(
      children: [
        Row(
          children: [
            if (!awaitingAcceptance && (open || canAgree)) ...[
              Expanded(
                child: OutlinedButton.icon(
                  style: compact,
                  onPressed: canAgree ? () => _open('/acuerdo') : null,
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: UiText(agreeLabel),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: OutlinedButton.icon(
                style: compact,
                onPressed: deal == null ? null : () => _open('/cierre'),
                icon: const Icon(Icons.check, size: 18),
                label: const UiText('Gestionar cierre'),
              ),
            ),
          ],
        ),
        if (!detail.isBuyer(_controller.myId) && !detail.contactClosed) ...[
          Builder(
            builder: (context) {
              final phone = context.watch<SessionController>().me?.paymentPhone;
              return TextButton.icon(
                onPressed: _controller.sending
                    ? null
                    : () async {
                        if (!validPaymentPhone(phone)) {
                          await _push('/perfil/editar');
                          return;
                        }
                        final error = await _controller.sharePaymentPhone(
                          phone,
                        );
                        if (mounted && error != null) {
                          setState(() => _sendError = error);
                        }
                      },
                icon: const Icon(Icons.phone_outlined),
                label: UiText(
                  validPaymentPhone(phone)
                      ? 'Compartir número de cobro: $phone'
                      : 'Configurar número de cobro',
                ),
              );
            },
          ),
          const UiText(
            'Solo se enviará a esta conversación cuando lo compartas.',
            style: TextStyle(color: upcxMuted, fontSize: 12),
          ),
        ],
        TextButton.icon(
          onPressed: deal == null ? null : () => _open('/comprobante'),
          icon: const Icon(Icons.receipt_long_outlined),
          label: const UiText('Adjuntar evidencia de pago'),
        ),
      ],
    );
  }

  Widget _closedBar(ConversationDetail detail) => Container(
    width: double.infinity,
    color: upcxCream,
    padding: const EdgeInsets.fromLTRB(upcxGutter, 8, upcxGutter, 8),
    child: Semantics(
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiText(
            detail.blockedByMe
                ? 'Bloqueaste a ${detail.counterpartName(_controller.myId)}, así que ya no pueden escribirse. El historial sigue disponible.'
                : 'Esta conversación ya no admite mensajes. El historial sigue disponible.',
            style: const TextStyle(color: upcxMuted, fontSize: 13, height: 1.4),
          ),
          if (detail.blockedByMe)
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => _openSafety(detail),
              child: const UiText('Gestionar el bloqueo'),
            ),
        ],
      ),
    ),
  );

  Widget _composerBar() => Container(
    color: upcxCream,
    padding: const EdgeInsets.symmetric(horizontal: upcxGutter, vertical: 8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_sendError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: UiText(
              '${translate(_sendError!)} Tu mensaje sigue escrito; intenta enviarlo otra vez.',
              style: const TextStyle(color: upcxGranateDeep, fontSize: 13),
            ),
          ),
        Row(
          children: [
            Material(
              color: Colors.white,
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: translate('Adjuntar evidencia de pago'),
                onPressed: _controller.detail?.deal == null
                    ? null
                    : () => _open('/comprobante'),
                icon: const Icon(Icons.attach_file),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _composer,
                minLines: 1,
                maxLines: 4,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                decoration: localizedInputDecoration(
                  context,
                  hintText: 'Escribe un mensaje...',
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 8),
            _SendButton(
              enabled: _composer.text.trim().isNotEmpty && !_controller.sending,
              sending: _controller.sending,
              onPressed: _send,
            ),
          ],
        ),
      ],
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.onBack,
    required this.onSafety,
    required this.onProfile,
  });

  final String name;
  final VoidCallback onBack;
  final VoidCallback? onSafety;
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(4),
    child: Row(
      children: [
        IconButton(
          tooltip: translate('Volver'),
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: displayStyle(size: 16),
              ),
              const UiText(
                'Correo UPC verificado',
                style: TextStyle(color: upcxMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        if (onSafety != null)
          IconButton(
            tooltip: translate('Reportar o bloquear'),
            onPressed: onSafety,
            icon: const Icon(Icons.flag_outlined),
          ),
        if (onProfile != null)
          IconButton(
            tooltip: translate('Ver perfil'),
            onPressed: onProfile,
            icon: const Icon(Icons.person_outline),
          ),
      ],
    ),
  );
}

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.enabled,
    required this.sending,
    required this.onPressed,
  });

  final bool enabled;
  final bool sending;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: translate('Enviar'),
    excludeFromSemantics: true,
    child: SizedBox(
      width: 48,
      height: 48,
      child: FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: EdgeInsets.zero,
          shape: const CircleBorder(),
        ),
        onPressed: enabled ? onPressed : null,
        child: sending
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                  semanticsLabel: translate('Enviar'),
                ),
              )
            : Icon(Icons.send, size: 20, semanticLabel: translate('Enviar')),
      ),
    ),
  );
}
