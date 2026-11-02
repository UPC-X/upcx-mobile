import '../../core/l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/models/models.dart';
import '../../core/l10n/language_selector.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import '../notifications/notifications_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final me = context.select<SessionController, Profile?>(
      (session) => session.me,
    );
    final details = me == null
        ? ''
        : [
            me.campus,
            me.career,
            me.cycle,
          ].whereType<String>().where((part) => part.isNotEmpty).join(' · ');
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Row(
            children: [
              Expanded(child: UiText('Perfil', style: displayStyle(size: 28))),
              const NotificationsButton(),
            ],
          ),
          const SizedBox(height: 20),
          if (me != null) ...[
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  InitialsAvatar(name: me.name, radius: 40),
                  const SizedBox(height: 14),
                  Text(
                    me.name,
                    textAlign: TextAlign.center,
                    style: displayStyle(size: 22),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    me.email,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: upcxMuted),
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      details,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: upcxMuted),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const VerifiedPill(),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
          OutlinedButton.icon(
            onPressed: () => context.push('/perfil/editar'),
            icon: const Icon(Icons.edit_outlined),
            label: const UiText('Editar perfil'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.push('/reputacion'),
            icon: const Icon(Icons.star_outline),
            label: const UiText('Mi reputación'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.push('/historial'),
            icon: const Icon(Icons.history),
            label: const UiText('Historial de compras y ventas'),
          ),
          const SizedBox(height: 12),
          const LanguageSelector(),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.push('/notificaciones'),
            icon: const Icon(Icons.notifications_outlined),
            label: const UiText('Notificaciones'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.push('/mis-avisos'),
            icon: const Icon(Icons.inventory_2_outlined),
            label: const UiText('Mis avisos'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.push('/perfil/bloqueos'),
            icon: const Icon(Icons.block),
            label: const UiText('Personas bloqueadas'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.push('/soporte/historial'),
            icon: const Icon(Icons.support_agent_outlined),
            label: const UiText('Soporte'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => context.push('/terminos'),
            child: const UiText('Información de uso y privacidad'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => _confirmSignOut(context),
            child: const UiText('Cerrar sesión'),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => context.push('/perfil/eliminar-cuenta'),
            child: const UiText('Eliminar mi cuenta'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const UiText('¿Cerrar sesión?'),
        content: const UiText(
          'Para volver a entrar necesitarás un nuevo código enviado a tu correo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const UiText('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<SessionController>().signOut();
    }
  }
}
