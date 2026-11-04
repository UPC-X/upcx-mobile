import '../../core/l10n/locale_controller.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/models/chat_models.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_segmented.dart';
import '../../core/widgets/upcx_widgets.dart';
import 'inbox_controller.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(context.read<InboxController>().ensureLoaded());
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inbox = context.watch<InboxController>();
    final myId = context.read<SessionController>().me?.id ?? '';
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: inbox.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(upcxGutter, 12, upcxGutter, 16),
          children: [
            UiText('Chats', style: displayStyle()),
            const SizedBox(height: 4),
            const UiText(
              'Conecta y coordina con tu comunidad',
              style: TextStyle(color: upcxMuted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              onChanged: inbox.setQuery,
              textInputAction: TextInputAction.search,
              decoration: localizedInputDecoration(
                context,
                hintText: 'Buscar por persona o aviso',
                prefixIcon: Icon(Icons.search, color: upcxMuted),
              ),
            ),
            const SizedBox(height: 8),
            UpcxSegmented(
              labels: ['Todos', 'No leídos (${inbox.unreadConversations})'],
              selected: inbox.unreadOnly ? 1 : 0,
              onChanged: (index) => inbox.setUnreadOnly(index == 1),
            ),
            const SizedBox(height: 4),
            ..._content(context, inbox, myId),
            if (inbox.hasMore)
              TextButton(
                onPressed: inbox.loadingMore || inbox.loading
                    ? null
                    : inbox.loadMore,
                child: UiText(inbox.loadingMore ? 'Cargando…' : 'Cargar más'),
              ),
            if (inbox.error != null && inbox.items.isNotEmpty)
              UiText(inbox.error!, style: const TextStyle(color: upcxGranate)),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    InboxController inbox,
    String myId,
  ) {
    if (inbox.loading && inbox.items.isEmpty) {
      return [
        for (var i = 0; i < 3; i++)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: SizedBox(height: 64, child: SkeletonBlock()),
          ),
      ];
    }
    if (inbox.error != null && inbox.items.isEmpty) {
      return [
        StateMessage(
          icon: Icons.cloud_off_outlined,
          title: 'No pudimos cargar tus chats',
          message: inbox.error!,
          actionLabel: 'Reintentar',
          onAction: inbox.load,
        ),
      ];
    }
    if (inbox.items.isEmpty) {
      if (inbox.unreadOnly) {
        return const [
          StateMessage(
            icon: Icons.done_all,
            title: 'Todo leído',
            message: 'No tienes mensajes pendientes.',
          ),
        ];
      }
      return [
        StateMessage(
          icon: Icons.chat_bubble_outline,
          title: 'Aún no tienes conversaciones',
          message: 'Cuando escribas a alguien por un aviso, la conversación aparecerá aquí.',
          actionLabel: 'Explorar avisos',
          onAction: () => context.go('/inicio'),
        ),
      ];
    }
    final rows = inbox.visible;
    if (rows.isEmpty) {
      return [
        inbox.unreadOnly && _search.text.trim().isEmpty
            ? const StateMessage(
                icon: Icons.done_all,
                title: 'Todo leído',
                message: 'No tienes mensajes pendientes.',
              )
            : StateMessage(
                icon: Icons.search_off,
                title: 'Sin resultados',
                message: inbox.hasMore
                    ? 'No hay coincidencias en los chats cargados. '
                          'Carga más o prueba otro nombre.'
                    : 'Prueba con otro nombre o el título del aviso.',
              ),
      ];
    }
    return [
      for (final item in rows) _ConversationRow(item: item, myId: myId),
      const SizedBox(height: 16),
      const Center(
        child: UiText(
          'Tus conversaciones, más recientes primero.',
          style: TextStyle(color: upcxMuted, fontSize: 13),
        ),
      ),
    ];
  }
}

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({required this.item, required this.myId});

  final ConversationSummary item;
  final String myId;

  @override
  Widget build(BuildContext context) {
    final inbox = context.read<InboxController>();
    final unread = item.unreadCount > 0;
    final name = item.counterpartName(myId);
    final isSeller = !item.isBuyer(myId);
    final preview = item.lastMessage ?? translate('Aún no hay mensajes');
    return InkWell(
      onTap: () => unawaited(
        context.push<void>('/chats/${item.id}').then((_) => inbox.refresh()),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InitialsAvatar(name: name, radius: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: unread
                              ? FontWeight.w700
                              : FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isSeller
                            ? '${item.title} · ${translate('Tu aviso')}'
                            : item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: upcxGranateDeep,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: unread ? upcxInk : upcxMuted,
                          fontWeight: unread
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    UiText(
                      formatDayLabel(item.lastMessageAt ?? item.lastActivityAt),
                      style: const TextStyle(color: upcxMuted, fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    if (unread)
                      Container(
                        constraints: const BoxConstraints(minWidth: 22),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: upcxGranate,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: UiText(
                          '${item.unreadCount}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: upcxLine),
        ],
      ),
    );
  }
}
