import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../features/auth/access_screen.dart';
import '../../features/auth/verify_code_screen.dart';
import '../../features/catalog/catalog_screen.dart';
import '../../features/listing/listing_detail_screen.dart';
import '../../features/pending/pending_screens.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/profile/public_profile_screen.dart';
import '../../features/saved/saved_screen.dart';
import '../session/session_controller.dart';
import '../widgets/upcx_widgets.dart';

GoRouter buildRouter(SessionController session) => GoRouter(
  initialLocation: '/inicio',
  refreshListenable: session,
  redirect: (context, state) {
    final path = state.matchedLocation;
    final onAccess = path.startsWith('/acceso');
    return switch (session.status) {
      SessionStatus.unknown ||
      SessionStatus.offline => path == '/' ? null : '/',
      SessionStatus.signedOut => onAccess ? null : '/acceso',
      SessionStatus.signedIn => onAccess || path == '/' ? '/inicio' : null,
    };
  },
  routes: [
    GoRoute(path: '/', builder: (context, state) => const _Splash()),
    GoRoute(path: '/acceso', builder: (context, state) => const AccessScreen()),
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
      builder: (context, state) =>
          ListingDetailScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/estudiantes/:id',
      builder: (context, state) =>
          PublicProfileScreen(id: state.pathParameters['id']!),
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
              builder: (context, state) => const PublishPendingScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/chats',
              builder: (context, state) => const ChatsPendingScreen(),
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

class _MainShell extends StatelessWidget {
  const _MainShell({required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: shell,
    bottomNavigationBar: UpcxBottomBar(
      currentIndex: shell.currentIndex,
      onTap: (index) =>
          shell.goBranch(index, initialLocation: index == shell.currentIndex),
    ),
  );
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
          message: 'No pudimos confirmar tu sesión. Si el servidor estaba dormido, tarda cerca de un minuto en responder.',
          actionLabel: 'Reintentar',
          onAction: session.restore,
        ),
      ),
    );
  }
}
