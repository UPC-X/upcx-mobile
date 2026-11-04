import '../../core/l10n/locale_controller.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/models/notification_models.dart';
import '../../core/session/summary_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_segmented.dart';
import '../../core/widgets/upcx_widgets.dart';
import 'notifications_controller.dart';

class NotificationsButton extends StatelessWidget {
  const NotificationsButton({super.key});

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(
      context,
    ); // Rebuild when the application's selected locale changes.
    final count = context.select<SummaryController, int>(
      (summary) => summary.value.unreadNotifications,
    );
    return IconButton(
      tooltip: translate(
        count == 0 ? 'Notificaciones' : 'Notificaciones: $count sin leer',
      ),
      onPressed: () => context.push('/notificaciones'),
      icon: Badge(
        isLabelVisible: count > 0,
        label: UiText(count > 99 ? '99+' : '$count'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => NotificationsController(
      context.read<UpcxApi>(),
      context.read<SummaryController>(),
    )..load(),
    child: const _NotificationsView(),
  );
}

class _NotificationsView extends StatefulWidget {
  const _NotificationsView();

  @override
  State<_NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<_NotificationsView>
    with WidgetsBindingObserver {
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPolling();
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      final controller = context.read<NotificationsController>();
      if (!controller.loading &&
          !controller.marking &&
          ModalRoute.of(context)?.isCurrent == true) {
        unawaited(controller.load());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      unawaited(context.read<NotificationsController>().load());
    } else {
      _poll?.cancel();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _markRead({ActivityNotification? item}) async {
    final controller = context.read<NotificationsController>();
    final messenger = ScaffoldMessenger.of(context);
    final error = await controller.markRead(item: item);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: UiText(error)));
    }
  }

  Future<void> _open(ActivityNotification item) async {
    await _markRead(item: item);
    final destination = item.destination;
    if (mounted && destination != null) {
      await context.push(destination);
      if (mounted) {
        await context.read<NotificationsController>().load();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<NotificationsController>();
    final unread = context.select<SummaryController, int>(
      (summary) => summary.value.unreadNotifications,
    );
    return Scaffold(
      appBar: AppBar(title: const UiText('Notificaciones')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: controller.load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(upcxGutter, 8, upcxGutter, 24),
            children: [
              Row(
                children: [
                  Expanded(
                    child: UiText(
                      unread == 0 ? 'Estás al día' : '$unread sin leer',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerRight,
                    ),
                    onPressed: unread == 0 || controller.marking
                        ? null
                        : () => _markRead(),
                    child: const UiText('Marcar todas leídas'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              UpcxSegmented(
                labels: const ['Todas', 'Sin leer'],
                selected: controller.unreadOnly ? 1 : 0,
                onChanged: (index) => controller.setUnreadOnly(index == 1),
              ),
              const SizedBox(height: 16),
              if (controller.loading && controller.items.isEmpty)
                const Center(child: CircularProgressIndicator())
              else if (controller.error != null && controller.items.isEmpty)
                StateMessage(
                  icon: Icons.cloud_off_outlined,
                  title: 'No pudimos cargar tus notificaciones',
                  message: controller.error!,
                  actionLabel: 'Reintentar',
                  onAction: controller.load,
                )
              else if (controller.items.isEmpty)
                StateMessage(
                  icon: Icons.notifications_none,
                  title: controller.unreadOnly
                      ? 'Todo leído'
                      : 'Aún no tienes notificaciones',
                  message:
                      'Aquí verás novedades de tus encuentros, '
                      'comprobantes y reseñas. Los mensajes están en Chats.',
                )
              else ...[
                UiText(
                  countLabel(
                    controller.total,
                    'notificación',
                    'notificaciones',
                  ),
                  style: const TextStyle(color: upcxMuted),
                ),
                const SizedBox(height: 8),
                for (final item in controller.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: item.isUnread ? upcxRose : Colors.white,
                      borderRadius: BorderRadius.circular(upcxRadiusCard),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(12),
                        leading: Icon(
                          item.kind.startsWith('payment_evidence_')
                              ? Icons.receipt_long_outlined
                              : item.kind == 'review_received'
                              ? Icons.star_outline_rounded
                              : Icons.event_outlined,
                          color: upcxGranate,
                        ),
                        title: UiText(
                          item.title,
                          style: TextStyle(
                            fontWeight: item.isUnread
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            [
                              if (item.actorName?.isNotEmpty == true)
                                item.actorName!,
                              if (item.listingTitle?.isNotEmpty == true)
                                item.listingTitle!,
                              '${formatDate(item.createdAt)} · '
                                  '${formatClock(item.createdAt)}',
                            ].join(' · '),
                          ),
                        ),
                        trailing: item.isUnread
                            ? const Icon(
                                Icons.circle,
                                size: 9,
                                color: upcxGranate,
                              )
                            : null,
                        onTap: controller.marking ? null : () => _open(item),
                      ),
                    ),
                  ),
                if (controller.hasMore)
                  TextButton(
                    onPressed: controller.loadingMore || controller.loading
                        ? null
                        : controller.loadMore,
                    child: UiText(
                      controller.loadingMore ? 'Cargando…' : 'Cargar más',
                    ),
                  ),
                if (controller.error != null)
                  UiText(
                    controller.error!,
                    style: const TextStyle(color: upcxGranate),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
