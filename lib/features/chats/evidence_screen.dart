import '../../core/l10n/locale_controller.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/widgets/photo_source_sheet.dart';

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

/// Shares and answers the payment receipts of a deal (M-12). [dealId] opens
/// the receipts of an earlier deal of the thread.
class EvidenceScreen extends StatefulWidget {
  const EvidenceScreen({super.key, required this.conversationId, this.dealId});

  final String conversationId;
  final String? dealId;

  @override
  State<EvidenceScreen> createState() => _EvidenceScreenState();
}

class _EvidenceScreenState extends State<EvidenceScreen>
    with WidgetsBindingObserver {
  late final UpcxApi _api;
  late final ConversationController _controller;
  final _picker = ImagePicker();
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  XFile? _picked;
  String? _method;

  /// The own receipt the next upload corrects.
  PaymentEvidence? _replacing;
  String? _amountError;
  String? _referenceError;
  String? _loadError;
  String? _error;
  Timer? _poll;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _api = context.read<UpcxApi>();
    _controller = ConversationController(
      api: _api,
      conversationId: widget.conversationId,
      myId: context.read<SessionController>().me?.id ?? '',
      onMarkedRead: context.read<SummaryController?>()?.refreshAfterChange,
    )..addListener(_onChanged);
    unawaited(_loadAll());
    _poll = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refreshVisible(),
    );
  }

  Future<void> _refreshVisible() async {
    if (!mounted ||
        _refreshing ||
        _controller.loading ||
        _controller.acting ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    _refreshing = true;
    try {
      await _controller.refresh();
      if (mounted && !_controller.acting) {
        await _controller.loadEvidences();
        if (mounted && _loadError != null) {
          setState(() => _loadError = null);
        }
      }
    } catch (_) {
      // Keep the last snapshot and the draft; a later foreground poll retries.
    } finally {
      _refreshing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refreshVisible());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    // Finish the initial read before polling, so its delayed error cannot
    // replace the result of a more recent successful refresh.
    _refreshing = true;
    try {
      await _controller.load();
      await _controller.loadEvidences();
    } catch (e) {
      if (mounted) {
        setState(() => _loadError = userMessage(e));
      }
    } finally {
      _refreshing = false;
    }
  }

  void _onChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _pick() async {
    final source = await choosePhotoSource(context);
    if (source == null) return;
    final file = await _picker.pickImage(
      source: source == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
    );
    if (file != null && mounted) {
      setState(() {
        _picked = file;
        _error = null;
      });
    }
  }

  void _clearForm() {
    _picked = null;
    _method = null;
    _replacing = null;
    _amount.clear();
    _reference.clear();
    _amountError = null;
    _referenceError = null;
  }

  /// Starts from what the receipt declared, so only the wrong part changes.
  void _startCorrection(PaymentEvidence receipt) => setState(() {
    _clearForm();
    _replacing = receipt;
    _method = receipt.method;
    _amount.text = receipt.amount?.toStringAsFixed(2) ?? '';
    _reference.text = receipt.reference ?? '';
    _error = null;
  });

  Future<void> _share() async {
    final file = _picked;
    setState(() {
      _amountError = amountError(_amount.text);
      _referenceError = referenceError(_reference.text);
      _error = null;
    });
    if (file == null || _amountError != null || _referenceError != null) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const UiText('¿Adjuntar esta evidencia?'),
        content: const UiText(
          'La otra persona podrá ver esta imagen. Revisa que no incluya '
          'información privada innecesaria.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const UiText('Revisar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const UiText('Compartir'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final error = await _controller.attachEvidence(
      file.path,
      fields: evidenceFields(
        method: _method,
        amount: _amount.text,
        reference: _reference.text,
        replacesId: _replacing?.id,
      ),
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _error = error;
      if (error == null) {
        _clearForm();
      }
    });
    if (error == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: UiText('Evidencia adjuntada')));
    }
  }

  Future<void> _markReceived(PaymentEvidence receipt) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const UiText('¿Confirmar que recibiste el pago?'),
        content: const UiText(
          'Confírmalo solo si el dinero ya llegó a tu cuenta. Es tu '
          'declaración, no una verificación de UPC-X, y no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const UiText('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const UiText('Confirmar recepción'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _answer(receipt, received: true);
    }
  }

  Future<void> _dispute(PaymentEvidence receipt, String author) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => TextPromptDialog(
        title: '¿Reportar una discrepancia?',
        message:
            'Indica qué no coincide para que $author pueda corregir la '
            'evidencia.',
        label: 'Qué no coincide (opcional)',
        helper: 'Hasta 300 caracteres.',
        maxLength: noteLimit,
        confirmLabel: 'Reportar discrepancia',
      ),
    );
    if (note != null) {
      await _answer(receipt, received: false, note: note);
    }
  }

  Future<void> _answer(
    PaymentEvidence receipt, {
    required bool received,
    String note = '',
  }) async {
    setState(() => _error = null);
    final error = await _controller.answerEvidence(
      receipt,
      received: received,
      note: note,
    );
    if (mounted) {
      setState(() => _error = error);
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
    final deal = detail?.dealById(widget.dealId);
    final previous = deal != null && deal.id != detail?.deal?.id;
    final canUpload = !previous && (detail?.takesEvidence ?? false);
    return Scaffold(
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
                      'Comprobante de pago',
                      style: displayStyle(size: 18),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  upcxGutter,
                  4,
                  upcxGutter,
                  24,
                ),
                children: [
                  const UiText(
                    'El pago ocurre fuera de UPC-X. Adjuntar evidencia es '
                    'opcional: una imagen compartida no confirma el pago.',
                    style: TextStyle(color: upcxMuted, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  if (previous) ...[
                    InfoPanel(
                      icon: Icons.history,
                      title: 'Acuerdo anterior',
                      body:
                          'Estás viendo las evidencias del acuerdo del '
                          'encuentro del ${formatDate(deal.meetingAt)}.',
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
                  if (detail != null && deal == null)
                    const InfoPanel(
                      icon: Icons.event_outlined,
                      title: 'Primero acuerden un encuentro',
                      body: 'Los comprobantes se adjuntan a un acuerdo.',
                    )
                  else if (detail != null && !canUpload)
                    const InfoPanel(
                      icon: Icons.lock_outline,
                      title: 'Solo lectura',
                      body:
                          'Puedes consultar las evidencias de este acuerdo. '
                          'Para adjuntar una nueva, el acuerdo debe estar '
                          'aceptado por ambos y, si el aviso es de unidad '
                          'única, reservado para él.',
                      tone: upcxMuted,
                      background: upcxSand,
                    )
                  else if (canUpload)
                    _form(),
                  for (final message in [
                    _loadError,
                    _error,
                  ].whereType<String>()) ...[
                    const SizedBox(height: 12),
                    UiText(
                      message,
                      style: const TextStyle(
                        color: upcxGranateDeep,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  ..._list(detail, deal, canUpload),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form() {
    final picked = _picked;
    final replacing = _replacing;
    final busy = _controller.acting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (replacing != null) ...[
          InfoPanel(
            icon: Icons.edit_outlined,
            title: 'Corrigiendo una evidencia',
            body:
                'Estás corrigiendo la evidencia del '
                '${formatDate(replacing.createdAt)}. La anterior se '
                'conservará en el historial.',
            tone: upcxGranateDeep,
            background: upcxRose,
            children: [
              OutlinedButton(
                onPressed: busy ? null : () => setState(_clearForm),
                child: const UiText('No corregir'),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (picked == null)
          FilledButton.icon(
            onPressed: busy ? null : _pick,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const UiText('Seleccionar imagen'),
          )
        else ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(upcxRadiusControl),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Image.file(
                File(picked.path),
                fit: BoxFit.contain,
                semanticLabel: translate(
                  'Vista previa de la imagen seleccionada',
                ),
              ),
            ),
          ),
          TextButton(
            onPressed: busy ? null : () => setState(() => _picked = null),
            child: const UiText('Quitar imagen'),
          ),
        ],
        const SizedBox(height: 16),
        const UiText(
          'Datos de la transferencia (opcional)',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const UiText(
          'Lo que declares acompaña la imagen; UPC-X no lo verifica.',
          style: TextStyle(color: upcxMuted, height: 1.4),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          borderRadius: BorderRadius.circular(upcxRadiusControl),
          style: upcxFieldText,
          initialValue: _method,
          decoration: localizedInputDecoration(
            context,
            contentPadding: upcxDropdownPadding,
            labelText: 'Medio de pago',
          ),
          items: [
            const DropdownMenuItem(value: null, child: UiText('Sin indicar')),
            for (final entry in paymentMethods.entries)
              DropdownMenuItem(value: entry.key, child: UiText(entry.value)),
          ],
          onChanged: busy ? null : (value) => setState(() => _method = value),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: localizedInputDecoration(
            context,
            labelText: 'Importe en soles',
            prefixIcon: const CurrencyPrefix(),
            errorText: _amountError,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _reference,
          maxLength: 4,
          decoration: localizedInputDecoration(
            context,
            labelText: 'Referencia',
            helperText: 'Los últimos 1 a 4 caracteres del número de operación.',
            helperMaxLines: 2,
            errorText: _referenceError,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: picked == null || busy ? null : _share,
          child: UiText(busy ? 'Adjuntando...' : 'Compartir evidencia'),
        ),
      ],
    );
  }

  List<Widget> _list(ConversationDetail? detail, Deal? deal, bool canUpload) {
    final me = _controller.myId;
    final items = [
      for (final item in _controller.evidences)
        if (item.dealId == deal?.id) item,
    ];
    if (_controller.loading && items.isEmpty) {
      return const [SizedBox(height: 160, child: SkeletonBlock())];
    }
    if (items.isEmpty) {
      return const [
        StateMessage(
          icon: Icons.receipt_long_outlined,
          title: 'Aún no hay comprobantes',
          message:
              'Cuando se comparta una captura, aparecerá aquí con su fecha.',
        ),
      ];
    }
    final busy = _controller.acting;
    return [
      for (final item in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: _EvidenceCard(
            evidence: item,
            mine: item.authorId == me,
            url: _api.absolute(item.imageUrl),
            headers: _api.headers,
            actions: [
              if (item.authorId != me &&
                  item.isSent &&
                  item.replacedBy == null) ...[
                FilledButton(
                  onPressed: busy ? null : () => _markReceived(item),
                  child: const UiText('Confirmar recepción'),
                ),
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => _dispute(
                          item,
                          detail?.counterpartName(me) ?? 'la otra persona',
                        ),
                  child: const UiText('Reportar discrepancia'),
                ),
              ],
              if (canUpload &&
                  item.authorId == me &&
                  !item.isReceived &&
                  item.replacedBy == null &&
                  _replacing?.id != item.id)
                OutlinedButton(
                  onPressed: busy ? null : () => _startCorrection(item),
                  child: const UiText('Corregir evidencia'),
                ),
            ],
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
    required this.actions,
  });

  final PaymentEvidence evidence;
  final bool mine;
  final String url;
  final Map<String, String> headers;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final details = declaredDetails(evidence);
    final note = evidence.note;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(upcxRadiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(upcxRadiusControl),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Image.network(
                url,
                headers: headers,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : const ColoredBox(color: upcxSand),
                errorBuilder: (context, error, stack) => const ColoredBox(
                  color: upcxSand,
                  child: Center(
                    child: Icon(Icons.broken_image_outlined, color: upcxMuted),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          UiText(
            evidenceStatusLabel(evidence.status),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: evidence.isDisputed
                  ? upcxGranateDeep
                  : evidence.isReceived
                  ? upcxTeal
                  : upcxInk,
            ),
          ),
          const SizedBox(height: 4),
          UiText(
            '${translate(mine ? 'Enviado por ti' : 'Enviado por la otra persona')} · '
            '${formatDate(evidence.createdAt)} ${formatClock(evidence.createdAt)}',
            style: const TextStyle(color: upcxMuted, fontSize: 13),
          ),
          if (details != null) ...[
            const SizedBox(height: 4),
            Text(details, style: const TextStyle(height: 1.4)),
          ],
          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: 4),
            UiText('Nota: $note', style: const TextStyle(height: 1.4)),
          ],
          if (evidence.replacesId != null)
            const UiText(
              'Corrige una evidencia anterior.',
              style: TextStyle(color: upcxMuted, height: 1.4),
            ),
          if (evidence.replacedBy != null)
            const UiText(
              'Se corrigió con una evidencia más reciente.',
              style: TextStyle(color: upcxMuted, height: 1.4),
            ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }
}
