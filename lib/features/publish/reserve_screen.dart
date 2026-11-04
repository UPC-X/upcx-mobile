import '../../core/l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/models/chat_models.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';

/// The conversations opened on one listing, in the order the server sent them.
List<ConversationSummary> conversationsOfListing(
  Iterable<ConversationSummary> all,
  String listingId,
) => [
  for (final item in all)
    if (item.listingId == listingId) item,
];

/// Chooses the conversation the owner coordinates an own listing with (M-06c).
/// The listing is reserved when both sides accept the agreement, so this
/// screen only opens the proposal and reserves nothing by itself.
class ReserveScreen extends StatefulWidget {
  const ReserveScreen({super.key, required this.listingId});

  final String listingId;

  @override
  State<ReserveScreen> createState() => _ReserveScreenState();
}

class _ReserveScreenState extends State<ReserveScreen> {
  late Future<List<ConversationSummary>> _future;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<ConversationSummary>> _load() async {
    final api = context.read<UpcxApi>();
    final rows = <ConversationSummary>[];
    var offset = 0;
    while (true) {
      final response = await api.send(
        '/conversations',
        query: {
          'listing_id': widget.listingId,
          'limit': '100',
          'offset': '$offset',
        },
      );
      final data = response.data as List;
      rows.addAll([
        for (final item in data)
          ConversationSummary.fromJson(Map<String, dynamic>.from(item as Map)),
      ]);
      offset += data.length;
      final total = int.tryParse(response.header('X-Total-Count') ?? '');
      if (data.isEmpty ||
          data.length < 100 ||
          (total != null && offset >= total)) {
        break;
      }
    }
    return rows;
  }

  void _retry() => setState(() {
    _selectedId = null;
    _future = _load();
  });

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/mis-avisos');
    }
  }

  @override
  Widget build(BuildContext context) {
    final myId = context.read<SessionController>().me?.id ?? '';
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, upcxGutter, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: translate('Volver'),
                    onPressed: _back,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: UiText(
                      'Reservar publicación',
                      style: displayStyle(size: 18),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<ConversationSummary>>(
                future: _future,
                builder: (context, snapshot) => _content(snapshot, myId),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(
    AsyncSnapshot<List<ConversationSummary>> snapshot,
    String myId,
  ) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snapshot.hasError) {
      return StateMessage(
        icon: Icons.cloud_off_outlined,
        title: 'No pudimos cargar las conversaciones',
        message: userMessage(snapshot.error!),
        actionLabel: 'Reintentar',
        onAction: _retry,
      );
    }
    final items = snapshot.data ?? const <ConversationSummary>[];
    if (items.isEmpty) {
      return StateMessage(
        icon: Icons.chat_bubble_outline,
        title: 'Aún no hay conversaciones',
        message: 'Cuando alguien te escriba desde este aviso, aparecerá aquí.',
        actionLabel: 'Volver',
        onAction: _back,
      );
    }
    ConversationSummary? selected;
    for (final item in items) {
      if (item.id == _selectedId) {
        selected = item;
      }
    }
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(upcxGutter, 8, upcxGutter, 12),
            children: [
              UiText('¿Con quién coordinarás?', style: displayStyle(size: 20)),
              const SizedBox(height: 4),
              const UiText(
                'Elige una conversación de este aviso.',
                style: TextStyle(color: upcxMuted, height: 1.4),
              ),
              const SizedBox(height: 12),
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ChoiceCard(
                    item: item,
                    myId: myId,
                    selected: item.id == _selectedId,
                    onTap: () => setState(() => _selectedId = item.id),
                  ),
                ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: upcxSand,
                  borderRadius: BorderRadius.circular(upcxRadiusCard),
                ),
                child: const UiText(
                  'El aviso se reservará cuando ambos acepten el encuentro.',
                  style: TextStyle(color: upcxInk, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(upcxGutter, 8, upcxGutter, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                onPressed: selected == null
                    ? null
                    : () => context.push('/chats/${selected!.id}/acuerdo'),
                child: UiText(
                  selected == null
                      ? 'Elige una conversación'
                      : 'Proponer acuerdo a ${selected.counterpartName(myId)}',
                ),
              ),
              TextButton(onPressed: _back, child: const UiText('Cancelar')),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.item,
    required this.myId,
    required this.selected,
    required this.onTap,
  });

  final ConversationSummary item;
  final String myId;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = item.counterpartName(myId);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(upcxRadiusCard),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? upcxRose : Colors.white,
          borderRadius: BorderRadius.circular(upcxRadiusCard),
          border: Border.all(
            color: selected ? upcxGranate : upcxLine,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            InitialsAvatar(name: name, radius: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      color: upcxInk,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  UiText(
                    'Conversación sobre ${item.title}',
                    style: const TextStyle(color: upcxMuted, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (selected) const Icon(Icons.check, color: upcxGranate),
          ],
        ),
      ),
    );
  }
}
