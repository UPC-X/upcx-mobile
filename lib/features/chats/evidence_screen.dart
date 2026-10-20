import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/models/chat_models.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import 'chat_widgets.dart';
import 'conversation_controller.dart';

/// Attaches and lists the payment proofs of a deal (M-12).
class EvidenceScreen extends StatefulWidget {
  const EvidenceScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  State<EvidenceScreen> createState() => _EvidenceScreenState();
}

class _EvidenceScreenState extends State<EvidenceScreen> {
  late final UpcxApi _api;
  late final ConversationController _controller;
  final _picker = ImagePicker();
  bool _attaching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _api = context.read<UpcxApi>();
    _controller = ConversationController(
      api: _api,
      conversationId: widget.conversationId,
      myId: context.read<SessionController>().me?.id ?? '',
    )..addListener(_onChanged);
    unawaited(_loadAll());
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await _controller.load();
    try {
      await _controller.loadEvidences();
    } catch (e) {
      if (mounted) {
        setState(() => _error = userMessage(e));
      }
    }
  }

  void _onChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _attach() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (file == null || !mounted) {
      return;
    }
    setState(() {
      _attaching = true;
      _error = null;
    });
    final error = await _controller.attachEvidence(file.path);
    if (mounted) {
      setState(() {
        _attaching = false;
        _error = error;
      });
    }
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/chats/${widget.conversationId}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _controller.detail;
    final hasDeal = detail?.deal != null;
    return Scaffold(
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
                  Text('Comprobante de pago', style: displayStyle(size: 22)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  const Text(
                    'Sube una captura del pago para respaldar el encuentro. '
                    'UPC-X no verifica pagos.',
                    style: TextStyle(color: upcxMuted, height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  if (detail != null && !hasDeal)
                    const InfoPanel(
                      icon: Icons.event_outlined,
                      title: 'Primero acuerden un encuentro',
                      body: 'Los comprobantes se adjuntan a un acuerdo.',
                    ),
                  if (detail != null && !hasDeal) const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: hasDeal && !_attaching ? _attach : null,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(_attaching ? 'Subiendo...' : 'Adjuntar imagen'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: upcxGranateDeep,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  ..._list(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _list() {
    final me = _controller.myId;
    final items = _controller.evidences;
    if (_controller.loading && items.isEmpty) {
      return const [SizedBox(height: 160, child: SkeletonBlock())];
    }
    if (items.isEmpty) {
      return const [
        StateMessage(
          icon: Icons.receipt_long_outlined,
          title: 'Aún no hay comprobantes',
          message: 'Cuando subas una captura, aparecerá aquí con su fecha.',
        ),
      ];
    }
    return [
      for (final item in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: _EvidenceCard(
            evidence: item,
            mine: item.authorId == me,
            url: _api.absolute(item.imageUrl),
            headers: _api.headers,
          ),
        ),
    ];
  }
}

class _EvidenceCard extends StatelessWidget {
  const _EvidenceCard({
    required this.evidence,
    required this.mine,
    required this.url,
    required this.headers,
  });

  final PaymentEvidence evidence;
  final bool mine;
  final String url;
  final Map<String, String> headers;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: Image.network(
              url,
              headers: headers,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : const ColoredBox(color: upcxSand),
              errorBuilder: (context, error, stack) => const ColoredBox(
                color: upcxSand,
                child: Center(
                  child: Icon(Icons.broken_image_outlined, color: upcxMuted),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '${mine ? 'Enviado por ti' : 'Enviado por la otra persona'} · '
          '${formatDate(evidence.createdAt)} ${formatClock(evidence.createdAt)}',
          style: const TextStyle(color: upcxMuted, fontSize: 13),
        ),
      ],
    ),
  );
}
