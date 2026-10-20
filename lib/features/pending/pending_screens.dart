import 'package:flutter/material.dart';

import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';

/// Publicar arrives in M2 (see the phase plan); until then the tab says so.
class PublishPendingScreen extends StatelessWidget {
  const PublishPendingScreen({super.key});

  @override
  Widget build(BuildContext context) => const _PendingView(
    title: 'Publicar',
    icon: Icons.add_photo_alternate_outlined,
    message: 'Publicar avisos llega en la siguiente entrega de la app.',
  );
}

/// Chats arrive in M3 (see the phase plan); until then the tab says so.
class ChatsPendingScreen extends StatelessWidget {
  const ChatsPendingScreen({super.key});

  @override
  Widget build(BuildContext context) => const _PendingView(
    title: 'Chats',
    icon: Icons.chat_bubble_outline,
    message: 'Tus conversaciones llegan en la siguiente entrega de la app.',
  );
}

class _PendingView extends StatelessWidget {
  const _PendingView({
    required this.title,
    required this.icon,
    required this.message,
  });

  final String title;
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: displayStyle(size: 28)),
          Expanded(
            child: Center(
              child: StateMessage(
                icon: icon,
                title: 'En preparación',
                message: message,
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Mientras tanto puedes explorar avisos y guardar tus favoritos.',
            textAlign: TextAlign.center,
            style: TextStyle(color: upcxMuted),
          ),
          const SizedBox(height: 16),
        ],
      ),
    ),
  );
}
