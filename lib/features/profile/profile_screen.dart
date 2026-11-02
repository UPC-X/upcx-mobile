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
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(upcxGutter, 4, upcxGutter, 8),
        children: [
          Row(
            children: [
              Expanded(child: UiText('Perfil', style: displayStyle())),
              const NotificationsButton(),
            ],
          ),
          const SizedBox(height: 4),
          if (me != null) ...[_ProfileCard(me: me), const SizedBox(height: 12)],
          const _Group(
            children: [
              _Row(
                icon: Icons.inventory_2_outlined,
                label: 'Mis avisos',
                route: '/mis-avisos',
              ),
              _Row(
                icon: Icons.history,
                label: 'Historial de compras y ventas',
                route: '/historial',
              ),
              _Row(
                icon: Icons.star_outline,
                label: 'Mi reputación',
                route: '/reputacion',
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _Group(
            children: [
              _Row(
                icon: Icons.edit_outlined,
                label: 'Editar perfil',
                route: '/perfil/editar',
              ),
              _LanguageRow(),
              _Row(
                icon: Icons.block,
                label: 'Personas bloqueadas',
                route: '/perfil/bloqueos',
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _Group(
            children: [
              _Row(
                icon: Icons.support_agent_outlined,
                label: 'Soporte',
                route: '/soporte/historial',
              ),
              _Row(
                icon: Icons.description_outlined,
                label: 'Información de uso y privacidad',
                route: '/terminos',
              ),
            ],
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: () => _confirmSignOut(context),
            icon: const Icon(Icons.logout, size: 18),
            label: const UiText('Cerrar sesión'),
          ),
          TextButton(
            onPressed: () => context.push('/perfil/eliminar-cuenta'),
            style: TextButton.styleFrom(foregroundColor: upcxMuted),
            child: const UiText(
              'Eliminar mi cuenta',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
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
          'Para volver a entrar usarás tu correo y tu contraseña.',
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

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.me});

  final Profile me;

  @override
  Widget build(BuildContext context) {
    final details = [
      me.campus,
      me.career,
      me.cycle,
    ].whereType<String>().where((part) => part.isNotEmpty).join(' · ');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(upcxRadiusCard),
      ),
      child: Row(
        children: [
          InitialsAvatar(name: me.name, radius: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(me.name, style: displayStyle(size: 16)),
                const SizedBox(height: 2),
                Text(
                  me.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: upcxMuted, fontSize: 13),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    details,
                    style: const TextStyle(color: upcxMuted, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 6),
                const VerifiedPill(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One white card with thin lines between its rows.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(upcxRadiusCard),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var index = 0; index < children.length; index++) ...[
          if (index > 0) const Divider(indent: 46),
          children[index],
        ],
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.route});

  final IconData icon;
  final String label;
  final String route;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, size: 22),
    title: UiText(label),
    trailing: const Icon(Icons.chevron_right, size: 20, color: upcxMuted),
    onTap: () => context.push(route),
  );
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.language, size: 22, color: upcxMuted),
              SizedBox(width: 12),
              UiText('Idioma', style: TextStyle(fontWeight: FontWeight.w500)),
            ],
          ),
        ),
        const LanguageSelector(),
      ],
    ),
  );
}
