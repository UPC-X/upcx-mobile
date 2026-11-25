import '../../core/l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/models/chat_models.dart';
import '../../core/models/models.dart';
import '../../core/session/session_controller.dart';
import '../../core/session/summary_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import '../publish/listing_repository.dart';
import 'chat_widgets.dart';
import 'conversation_controller.dart';
import 'deal_rules.dart';

/// Closes a trade on its price, or changes the open one (M-11). Where and when
/// are optional: students who settle them in the chat send the price alone.
/// Once a deal closes, the thread takes another proposal while attempts remain.
class DealScreen extends StatefulWidget {
  const DealScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  State<DealScreen> createState() => _DealScreenState();
}

class _DealScreenState extends State<DealScreen> {
  late final ConversationController _controller;
  late final Future<Meta> _meta;
  final _point = TextEditingController();
  final _price = TextEditingController();
  DateTime? _when;

  /// Whether the proposal names a place and a time; off, the price goes alone.
  bool _withMeeting = false;
  bool _filled = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final api = context.read<UpcxApi>();
    _controller = ConversationController(
      api: api,
      conversationId: widget.conversationId,
      myId: context.read<SessionController>().me?.id ?? '',
      onMarkedRead: context.read<SummaryController?>()?.refreshAfterChange,
    )..addListener(_onChanged);
    _meta = ListingRepository(api).meta();
    _controller.load();
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    _point.dispose();
    _price.dispose();
    super.dispose();
  }

  /// Fills the form once: a first proposal starts from the listing price, and
  /// the next one from the place and price of the deal that closed.
  void _onChanged() {
    final detail = _controller.detail;
    if (detail != null && !_filled) {
      _filled = true;
      final deal = detail.deal;
      _point.text = deal?.meetingPoint ?? '';
      _price.text = (deal?.price ?? detail.price).toStringAsFixed(2);
      final at = deal != null && deal.isOpen ? deal.meetingAt : null;
      _withMeeting = at != null;
      _when = at?.toLocal() ?? _tomorrowNoon();
      if (_point.text.isEmpty) _suggestPlace(detail.campus);
    }
    if (mounted) {
      setState(() {});
    }
  }

  /// A first trade opens with the first suggested point of the campus, so a
  /// proposal is one tap away; it stays editable and never replaces a choice.
  Future<void> _suggestPlace(String campus) async {
    try {
      final points = (await _meta).suggestedMeetingPoints[campus];
      if (!mounted || points == null || points.isEmpty) return;
      if (_point.text.isEmpty) setState(() => _point.text = points.first);
    } catch (_) {
      // Without the suggestions the place is simply typed.
    }
  }

  /// "Hoy", "Mañana" or a short date: how a meeting is actually agreed.
  String _dayLabel(DateTime when) {
    final now = DateTime.now();
    final days = DateTime(
      when.year,
      when.month,
      when.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;
    if (days == 0) return 'Hoy';
    if (days == 1) return 'Mañana';
    return formatShortDate(when);
  }

  DateTime _tomorrowNoon() {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    return DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 12);
  }

  Future<void> _pickDate() async {
    final current = _when ?? _tomorrowNoon();
    final today = DateTime.now();
    final first = DateTime(today.year, today.month, today.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isBefore(first) ? first : current,
      firstDate: first,
      lastDate: first.add(const Duration(days: 90)),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _when = DateTime(
        picked.year,
        picked.month,
        picked.day,
        current.hour,
        current.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final current = _when ?? _tomorrowNoon();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _when = DateTime(
        current.year,
        current.month,
        current.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _submit(ConversationDetail detail) async {
    final current = detail.deal;
    final dealId = current != null && current.isOpen ? current.id : null;
    final point = _point.text.trim();
    final price = parseDealPrice(_price.text);
    final when = _when;
    if (price == null) {
      return _fail(priceError);
    }
    if (_withMeeting && point.isEmpty) {
      return _fail('Escribe el lugar del encuentro.');
    }
    if (_withMeeting && point.length > 200) {
      return _fail('El lugar no puede superar 200 caracteres.');
    }
    if (_withMeeting && (when == null || !when.isAfter(DateTime.now()))) {
      return _fail('Elige una fecha y una hora futuras.');
    }
    setState(() => _error = null);
    final error = await _controller.act(
      '/deal',
      method: dealId == null ? 'POST' : 'PUT',
      body: {
        'dealId': ?dealId,
        'price': price,
        'campus': detail.campus,
        if (_withMeeting) 'meetingPoint': point,
        if (_withMeeting) 'meetingAt': when!.toUtc().toIso8601String(),
      },
    );
    if (!mounted) {
      return;
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    _close();
  }

  void _fail(String message) => setState(() => _error = message);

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
                ],
              ),
            ),
            Expanded(child: _body(detail)),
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
          title: 'No pudimos abrir el acuerdo',
          message: _controller.error ?? 'Inténtalo de nuevo.',
          actionLabel: 'Reintentar',
          onAction: _controller.load,
        ),
      );
    }
    final deal = detail.deal;
    final open = deal != null && deal.isOpen;
    final editable = open ? detail.canReschedule : detail.canPropose;
    final rescheduling = deal != null && deal.isAgreed;
    final next = nextStepText(detail);
    return ListView(
      padding: const EdgeInsets.fromLTRB(upcxGutter, 4, upcxGutter, 24),
      children: [
        UiText(
          deal == null
              ? 'Cerrar trato'
              : !open
              ? 'Nuevo trato'
              : deal.isAgreed
              ? (deal.meetingAt == null ? 'Cambiar trato' : 'Reprogramar')
              : 'Cambiar propuesta',
          style: displayStyle(),
        ),
        const SizedBox(height: 12),
        if (!editable)
          InfoPanel(
            icon: Icons.lock_outline,
            title: detail.contactClosed
                ? 'Conversación cerrada'
                : open
                ? 'No se puede reprogramar'
                : deal == null
                ? 'Aviso no disponible'
                : dealStatusTitle(deal.status),
            body: detail.contactClosed && open
                ? closedDealText
                : detail.contactClosed
                ? 'Esta conversación ya no admite propuestas.'
                : open
                ? deal.anyConfirmed
                      ? 'Ya hay una confirmación de entrega; el encuentro no '
                            'puede cambiar.'
                      : 'El aviso ya no está disponible para este acuerdo.'
                : deal == null
                ? 'El aviso ya no está disponible para coordinar un encuentro.'
                : next ?? 'Este acuerdo ya no puede modificarse.',
            tone: upcxMuted,
            background: upcxSand,
          )
        else ...[
          if (deal != null && !open && next != null) ...[
            InfoPanel(
              icon: Icons.history,
              title: dealStatusTitle(deal.status),
              body: next,
              tone: upcxMuted,
              background: upcxSand,
            ),
            const SizedBox(height: 16),
          ],
          if (rescheduling) ...[
            const InfoPanel(
              icon: Icons.info_outline,
              title: 'Al reprogramar',
              body: 'La otra persona tendrá que aceptar los cambios otra vez.',
              tone: upcxGranateDeep,
              background: upcxRose,
            ),
            const SizedBox(height: 16),
          ],
          const _Label('Precio'),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: localizedInputDecoration(
              context,
              prefixIcon: const CurrencyPrefix(),
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _withMeeting,
            onChanged: (value) => setState(() => _withMeeting = value),
            title: const UiText(
              'Fijar lugar y hora',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: UiText(
              _withMeeting
                  ? 'Si no llega, podrás reportarlo.'
                  : 'Lo coordinan en el chat.',
              style: const TextStyle(color: upcxMuted, fontSize: 13),
            ),
          ),
          const CampusNotice(),
          if (_withMeeting) ...[
            const SizedBox(height: 4),
            // The trade happens on the campus of the listing; it is said once,
            // next to the place.
            Row(
              children: [
                const Expanded(child: _Label('Lugar')),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    detail.campus,
                    style: const TextStyle(color: upcxMuted, fontSize: 13),
                  ),
                ),
              ],
            ),
            TextField(
              controller: _point,
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: localizedInputDecoration(
                context,
                hintText: 'Ej. Biblioteca, piso 2',
                counterText: '',
              ),
            ),
            FutureBuilder<Meta>(
              future: _meta,
              builder: (context, snapshot) {
                final points =
                    snapshot.data?.suggestedMeetingPoints[detail.campus] ??
                    const <String>[];
                if (points.isEmpty) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final point in points)
                        ChoiceChip(
                          label: UiText(
                            snapshot.data?.meetingPointLabels[point] ?? point,
                          ),
                          selected: _point.text.trim() == point,
                          showCheckmark: false,
                          selectedColor: upcxRose,
                          backgroundColor: Colors.white,
                          side: BorderSide(
                            color: _point.text.trim() == point
                                ? upcxGranate
                                : upcxLine,
                          ),
                          onSelected: (_) =>
                              setState(() => _point.text = point),
                        ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            const _Label('Cuándo'),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: UiText(_when == null ? 'Fecha' : _dayLabel(_when!)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickTime,
                    icon: const Icon(Icons.schedule, size: 18),
                    label: UiText(_when == null ? 'Hora' : formatClock(_when!)),
                  ),
                ),
              ],
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            UiText(
              _error!,
              style: const TextStyle(color: upcxGranateDeep, height: 1.4),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _controller.acting ? null : () => _submit(detail),
            child: UiText(
              _controller.acting
                  ? 'Enviando...'
                  : open
                  ? 'Enviar cambios'
                  : 'Enviar propuesta',
            ),
          ),
        ],
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: UiText(
      text,
      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
    ),
  );
}
