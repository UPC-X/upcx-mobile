import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../features/auth/access_screen.dart';
import '../../features/auth/recover_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../features/auth/terms_acceptance_screen.dart';
import '../../features/auth/verify_code_screen.dart';
import '../../features/catalog/catalog_screen.dart';
import '../../features/chats/closure_screen.dart';
import '../../features/chats/conversation_screen.dart';
import '../../features/chats/deal_screen.dart';
import '../../features/chats/inbox_controller.dart';
import '../../features/chats/inbox_screen.dart';
import '../../features/listing/listing_detail_screen.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/profile/account_deletion_screen.dart';
import '../../features/profile/blocks_screen.dart';
import '../../features/profile/measurement_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/profile/edit_profile_screen.dart';
import '../../features/profile/history_screen.dart';
import '../../features/support/support_requests_screen.dart';
import '../../features/profile/public_profile_screen.dart';
import '../../features/publish/my_listings_screen.dart';
import '../../features/publish/publish_screen.dart';
import '../../features/publish/reserve_screen.dart';
import '../../features/saved/saved_screen.dart';
import '../../features/support/support_screen.dart';
import '../../features/support/terms_screen.dart';
import '../session/session_controller.dart';
import '../session/summary_controller.dart';
import '../widgets/upcx_widgets.dart';
import 'keyboard_observer.dart';
import '../models/models.dart';
import 'tab_activity.dart';

GoRouter buildRouter(SessionController session) => GoRouter(
  initialLocation: '/inicio',
  observers: [KeyboardObserver()],
  refreshListenable: session.statusChanges,
  redirect: (context, state) {
    final path = state.matchedLocation;
    final onAccess = path.startsWith('/acceso');
    if (path == '/terminos') return null;
    return switch (session.status) {
      SessionStatus.unknown ||
      SessionStatus.offline => path == '/' ? null : '/',
      SessionStatus.signedOut => onAccess ? null : '/acceso',
      SessionStatus.signedIn => onAccess || path == '/' ? '/inicio' : null,
    };
  },
  routes: [
    GoRoute(
      path: '/terminos',
      builder: (context, state) => const TermsScreen(),
    ),
    GoRoute(
      path: termsAcceptancePath,
      builder: (context, state) => const TermsAcceptanceScreen(),
    ),
    GoRoute(path: '/', builder: (context, state) => const _Splash()),
    GoRoute(path: '/acceso', builder: (context, state) => const AccessScreen()),
    GoRoute(
      path: '/acceso/registro',
      builder: (context, state) => const RegisterScreen(),
    ),
    GoRoute(
      path: '/acceso/recuperar',
      builder: (context, state) {
        final email = state.extra;
        return RecoverScreen(email: email is String ? email : '');
      },
    ),
    GoRoute(
      path: '/acceso/verificar',
      builder: (context, state) {
        final args = state.extra;
        return args is VerifyArgs
            ? VerifyCodeScreen(args: args)
            : const AccessScreen();
      },
    ),
    GoRoute(
      path: '/aviso/:id',
      builder: (context, state) => ListingDetailScreen(
        id: state.pathParameters['id']!,
        initial: state.extra is Listing ? state.extra as Listing : null,
      ),
    ),
    GoRoute(
      path: '/aviso/:id/editar',
      builder: (context, state) =>
          EditListingScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/aviso/:id/republicar',
      builder: (context, state) =>
          EditListingScreen(id: state.pathParameters['id']!, republish: true),
    ),
    GoRoute(
      path: '/aviso/:id/reservar',
      builder: (context, state) =>
          ReserveScreen(listingId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/estudiantes/:id',
      builder: (context, state) =>
          PublicProfileScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/perfil/editar',
      builder: (context, state) => const EditProfileScreen(),
    ),
    GoRoute(
      path: '/perfil/bloqueos',
      builder: (context, state) => const BlocksScreen(),
    ),
    GoRoute(
      path: '/perfil/medicion',
      builder: (context, state) => const MeasurementScreen(),
    ),
    GoRoute(
      path: '/perfil/eliminar-cuenta',
      builder: (context, state) => const AccountDeletionScreen(),
    ),
    GoRoute(
      path: '/historial',
      builder: (context, state) => const HistoryScreen(),
    ),
    GoRoute(
      path: '/reputacion',
      builder: (context, state) =>
          PublicProfileScreen(id: session.me!.id, own: true),
    ),
    GoRoute(
      path: '/soporte/historial',
      builder: (context, state) => const SupportRequestsScreen(),
    ),
    GoRoute(
      path: '/notificaciones',
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: '/soporte',
      builder: (context, state) => const SupportScreen(),
    ),
    GoRoute(
      path: '/mis-avisos',
      builder: (context, state) => const MyListingsScreen(),
    ),
    GoRoute(
      path: '/chats/:id',
      builder: (context, state) =>
          ConversationScreen(id: state.pathParameters['id']!),
      routes: [
        GoRoute(
          path: 'acuerdo',
          builder: (context, state) =>
              DealScreen(conversationId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: 'cierre',
          builder: (context, state) => ClosureScreen(
            conversationId: state.pathParameters['id']!,
            dealId: state.uri.queryParameters['acuerdo'],
          ),
        ),
        // Receipts now travel as photos in the chat; old links open the deal.
        GoRoute(
          path: 'comprobante',
          redirect: (context, state) => Uri(
            path: '/chats/${state.pathParameters['id']}/cierre',
            queryParameters: state.uri.queryParameters.isEmpty
                ? null
                : state.uri.queryParameters,
          ).toString(),
        ),
      ],
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => _MainShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/inicio',
              builder: (context, state) => const CatalogScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/guardados',
              builder: (context, state) => const SavedScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/publicar',
              builder: (context, state) => const PublishScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/chats',
              builder: (context, state) => const InboxScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/perfil',
              builder: (context, state) => const ProfileScreen(),
            ),
          ],
        ),
      ],
    ),
  ],
);

/// Bottom navigation. Keeps the Chats badge fresh while the app is open.
class _MainShell extends StatefulWidget {
  const _MainShell({required this.shell});

  final StatefulNavigationShell shell;

  @override
  State<_MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<_MainShell> with WidgetsBindingObserver {
  Timer? _poll;
  final _tabs = TabActivity();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _refresh();
      _startPolling();
    });
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  void _refresh({int? destination}) {
    if (!mounted) return;
    unawaited(context.read<SummaryController>().refresh());
    if ((destination ?? widget.shell.currentIndex) == 3 &&
        ModalRoute.of(context)?.isCurrent == true) {
      unawaited(context.read<InboxController>().ensureFresh());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _tabs.visit(widget.shell.currentIndex);
      _refresh();
      _startPolling();
    } else {
      _poll?.cancel();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tabs.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unread = context.select<SummaryController, int>(
      (summary) => summary.value.unreadConversations,
    );
    final termsPending = context.select<SessionController, bool>(
      (session) => session.me?.termsAccepted == false,
    );
    final shell = widget.shell;
    return Scaffold(
      body: ChangeNotifierProvider<TabActivity>.value(
        value: _tabs,
        // Keep the scrolling viewport below the status bar, not just its first
        // sliver: otherwise its safe padding scrolls away with the heading.
        child: SafeArea(bottom: false, child: shell),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (termsPending) const TermsBanner(),
          UpcxBottomBar(
            currentIndex: shell.currentIndex,
            chatBadge: unread,
            onTap: (index) {
              FocusManager.instance.primaryFocus?.unfocus();
              shell.goBranch(
                index,
                initialLocation: index == shell.currentIndex,
              );
              _tabs.visit(index);
              _refresh(destination: index);
            },
          ),
        ],
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    if (session.status != SessionStatus.offline) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      body: Center(
        child: StateMessage(
          icon: Icons.cloud_off_outlined,
          title: 'Sin conexión con UPC-X',
          message: 'No pudimos confirmar tu sesión. Si el servidor estaba inactivo, puede tardar hasta tres minutos en responder.',
          actionLabel: 'Reintentar',
          onAction: session.restore,
        ),
      ),
    );
  }
}
