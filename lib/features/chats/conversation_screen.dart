import '../../core/l10n/locale_controller.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/models/chat_models.dart';
import '../../core/session/session_controller.dart';
import '../../core/session/summary_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import '../safety/student_safety_dialog.dart';
import 'chat_widgets.dart';
import 'conversation_controller.dart';
import 'deal_rules.dart';
import 'trade_bar.dart';
import 'voice_notes.dart';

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
  final _picker = ImagePicker();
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

  /// Whether the composer is recording a voice note instead of words.
  bool _recording = false;

  Future<void> _sendVoice(String path, Duration length) async {
    setState(() => _recording = false);
    final error = await _controller.sendVoice(path, length);
    if (!mounted) return;
    if (_poll != null) _startPolling();
    if (error == null) {
      unawaited(File(path).delete().catchError((_) => File(path)));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: UiText(error),
        action: SnackBarAction(
          label: translate('Reintentar'),
          onPressed: () => unawaited(_sendVoice(path, length)),
        ),
      ),
    );
  }

  /// A photo goes straight from the gallery or the camera to the thread.
  Future<void> _sendPhoto(ImageSource source) async {
    if (_controller.sending) return;
    final file = await _picker.pickImage(source: source);
    if (file == null || !mounted) return;
    final error = await _controller.sendPhoto(file.path);
    if (!mounted) return;
    if (_poll != null) _startPolling();
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: UiText(error)));
    }
  }

  /// The phrases a trade is made of, one tap away.
  Future<void> _quickReplies() async {
    final phrase = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheet) => SafeArea(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(upcxGutter, 0, upcxGutter, 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final phrase in quickReplies)
                ActionChip(
                  label: UiText(phrase),
                  backgroundColor: upcxCream,
                  side: const BorderSide(color: upcxLine),
                  onPressed: () => Navigator.of(sheet).pop(translate(phrase)),
                ),
            ],
          ),
        ),
      ),
    );
    if (phrase == null || !mounted) return;
    final error = await _controller.send(phrase);
    if (!mounted) return;
    if (_poll != null) _startPolling();
    setState(() => _sendError = error);
  }

  void _openPhoto(String url) {
    showDialog<void>(
      context: context,
      builder: (dialog) => GestureDetector(
        onTap: () => Navigator.of(dialog).pop(),
        child: InteractiveViewer(
          maxScale: 4,
          child: Center(
            child: Image.network(
              url,
              headers: _api.headers,
              fit: BoxFit.contain,
              semanticLabel: translate('Foto'),
            ),
          ),
        ),
      ),
    );
  }

  /// Runs a deal step inline; errors go to a snackbar.
  Future<void> _act(String path, Map<String, dynamic> body) async {
    final error = await _controller.act(path, body: body);
    if (mounted && error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: UiText(error)));
    }
  }

  /// The stars are tapped on the bar; the sheet only adds the comment.
  Future<void> _rate(ConversationDetail detail, int stars) async {
    final review = await showModalBottomSheet<(int, String)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => ReviewSheet(
        rating: stars,
        name: firstName(detail.counterpartName(_controller.myId)),
      ),
    );
    if (review == null || !mounted) return;
    await _act('/reviews', {
      'dealId': detail.deal?.id,
      'rating': review.$1,
      if (review.$2.isNotEmpty) 'comment': review.$2,
    });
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
            if (detail != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  upcxGutter,
                  0,
                  upcxGutter,
                  4,
                ),
                child: TradeBar(
                  detail: detail,
                  myId: _controller.myId,
                  busy: _controller.acting,
                  imageUrl: _imageUrl,
                  onOpenListing: () => _push('/aviso/${detail.listingId}'),
                  onPropose: () => _open('/acuerdo'),
                  onAccept: () => _act('/deal/accept', {
                    'dealId': detail.deal?.id,
                    'revision': detail.deal?.revision,
                  }),
                  onDelivered: () =>
                      _act('/deal/confirm', {'dealId': detail.deal?.id}),
                  onRate: (stars) => _rate(detail, stars),
                  onDetails: () => _open('/cierre'),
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
    if (messages.isEmpty) {
      // The advice opens the thread; once they are talking it is not
      // repeated, and the form of the trade gives it again.
      return ListView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(upcxGutter, 4, upcxGutter, 12),
        children: const [
          CampusNotice(),
          Padding(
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
    final byId = {for (final message in messages) message.id: message};
    final other = firstName(detail.counterpartName(me));
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(upcxGutter, 4, upcxGutter, 12),
      itemCount: messages.length,
      itemBuilder: (context, i) {
        final message = messages[i];
        final mine = message.senderId == me;
        final quoted = byId[message.replyToId];
        final photo = message.hasPhoto && !message.isPending
            ? '${_api.baseUrl}/api/messages/${message.id}/photo'
            : null;
        final voice = message.hasVoice && !message.isPending
            ? '${_api.baseUrl}/api/messages/${message.id}/voice'
            : null;
        return Column(
          children: [
            if (i == 0 ||
                dayTitle(messages[i - 1].createdAt) !=
                    dayTitle(message.createdAt))
              DayDivider(label: dayTitle(message.createdAt)),
            MessageBubble(
              message: message,
              mine: mine,
              quoted: quoted,
              quotedAuthor: quoted == null
                  ? null
                  : quoted.senderId == me
                  ? translate('Tú')
                  : other,
              photoUrl: photo,
              photoHeaders: _api.headers,
              voiceUrl: voice,
              onOpenPhoto: photo == null ? null : () => _openPhoto(photo),
              onReply: message.isPending || detail.contactClosed
                  ? null
                  : () => _controller.replyTo(message),
              onReport: mine
                  ? null
                  : () => _openSafety(detail, messageId: message.id),
            ),
            if (mentionsPhone(message.content)) OutsideNote(mine: mine),
          ],
        );
      },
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
        if (_controller.replyingTo != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: QuotedMessage(
                    author: _controller.replyingTo!.senderId == _controller.myId
                        ? translate('Tú')
                        : firstName(
                            _controller.detail!.counterpartName(
                              _controller.myId,
                            ),
                          ),
                    message: _controller.replyingTo,
                  ),
                ),
                IconButton(
                  tooltip: translate('Cancelar respuesta'),
                  onPressed: () => _controller.replyTo(null),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        if (_recording)
          VoiceRecordingBar(
            onSend: (path, length) => unawaited(_sendVoice(path, length)),
            onClose: () => setState(() => _recording = false),
            onDenied: () {
              setState(() => _recording = false);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: UiText(
                    'Permite el micrófono en Ajustes para enviar notas de voz.',
                  ),
                ),
              );
            },
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: translate('Respuestas rápidas'),
                        onPressed: _controller.sending ? null : _quickReplies,
                        icon: const Icon(Icons.bolt_outlined),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _composer,
                          minLines: 1,
                          maxLines: 4,
                          maxLength: 2000,
                          textCapitalization: TextCapitalization.sentences,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: translate('Mensaje'),
                            counterText: '',
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      // While writing, the field takes the room of the photo
                      // buttons.
                      if (_composer.text.isEmpty) ...[
                        IconButton(
                          tooltip: translate('Elegir de la galería'),
                          onPressed: _controller.sending
                              ? null
                              : () => _sendPhoto(ImageSource.gallery),
                          icon: const Icon(Icons.image_outlined),
                        ),
                        IconButton(
                          tooltip: translate('Tomar una foto'),
                          onPressed: _controller.sending
                              ? null
                              : () => _sendPhoto(ImageSource.camera),
                          icon: const Icon(Icons.photo_camera_outlined),
                        ),
                      ] else
                        const SizedBox(width: 12),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Without words the round button records; with them it sends.
              if (_composer.text.trim().isEmpty && !_controller.sending)
                _MicButton(onPressed: () => setState(() => _recording = true))
              else
                _SendButton(
                  enabled:
                      _composer.text.trim().isNotEmpty && !_controller.sending,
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
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: displayStyle(size: 18),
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

class _MicButton extends StatelessWidget {
  const _MicButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: translate('Grabar nota de voz'),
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
        onPressed: onPressed,
        child: Icon(
          Icons.mic_none_rounded,
          size: 22,
          semanticLabel: translate('Grabar nota de voz'),
        ),
      ),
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
