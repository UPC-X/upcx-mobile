import '../../core/l10n/locale_controller.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/l10n/language_selector.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/inline_error.dart';
import 'auth_fields.dart';

class _AccountDeletedNotice extends StatelessWidget {
  const _AccountDeletedNotice();

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: upcxTealSoft,
        borderRadius: BorderRadius.circular(upcxRadiusControl),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiText(
            'Tu cuenta fue eliminada',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 4),
          UiText(
            'Cerramos tu sesión. Si quieres volver, puedes registrarte otra vez con tu correo.',
            style: TextStyle(height: 1.4),
          ),
        ],
      ),
    ),
  );
}

class AccessScreen extends StatefulWidget {
  const AccessScreen({super.key});

  @override
  State<AccessScreen> createState() => _AccessScreenState();
}

class _AccessScreenState extends State<AccessScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(context.read<SessionController>().api.prewarm());
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending || !(_form.currentState?.validate() ?? false)) {
      return;
    }
    final email = _email.text.trim().toLowerCase();
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      // Once signed in, the router moves this screen to the catalog.
      await context.read<SessionController>().signIn(email, _password.text);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = userMessage(error);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountDeleted = context.select<SessionController, bool>(
      (session) => session.accountDeleted,
    );
    // The large title would leave the form no room on a small or enlarged screen.
    final compact =
        MediaQuery.viewInsetsOf(context).bottom > 0 ||
        MediaQuery.sizeOf(context).height <
            680 * MediaQuery.textScalerOf(context).scale(1);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light clock over the hero, white system bar under the form.
      value: upcxSystemBars.copyWith(
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        // Shows through the rounded corners of the form.
        backgroundColor: upcxHeroBottom,
        body: Column(
          children: [
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [upcxHeroTop, upcxHeroBottom],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    upcxGutter,
                    4,
                    upcxGutter,
                    compact ? 12 : 36,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Image.asset(
                                'assets/brand/ticket-x.png',
                                width: 30,
                                height: 30,
                                excludeFromSemantics: true,
                              ),
                              const SizedBox(width: 6),
                              UiText(
                                'UPC-X',
                                style: displayStyle(
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 8),
                          const Flexible(child: LanguageSelector(onDark: true)),
                        ],
                      ),
                      if (!compact) ...[
                        const SizedBox(height: 20),
                        UiText(
                          'Tu campus.',
                          style: displayStyle(size: 28, color: Colors.white),
                        ),
                        UiText(
                          'Más posibilidades.',
                          style: displayStyle(size: 28, color: upcxHeroAccent),
                        ),
                        const SizedBox(height: 8),
                        const UiText(
                          'Compra, vende y contrata con otros estudiantes de tu campus.',
                          style: TextStyle(color: upcxHeroSoft, fontSize: 13),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Material(
                color: upcxCream,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(upcxRadiusSheet),
                ),
                clipBehavior: Clip.antiAlias,
                child: CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          upcxGutter,
                          20,
                          upcxGutter,
                          8 + MediaQuery.viewPaddingOf(context).bottom,
                        ),
                        child: AutofillGroup(
                          child: Form(
                            key: _form,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (accountDeleted) ...[
                                  const _AccountDeletedNotice(),
                                  const SizedBox(height: 16),
                                ],
                                UiText(
                                  'Ingresa con tu correo UPC',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 12),
                                EmailField(controller: _email),
                                const SizedBox(height: 12),
                                PasswordField(
                                  controller: _password,
                                  label: 'Contraseña',
                                  creating: false,
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => _submit(),
                                  validator: (value) => (value ?? '').isEmpty
                                      ? translate('Ingresa tu contraseña.')
                                      : null,
                                ),
                                if (_error != null) ...[
                                  const SizedBox(height: 12),
                                  InlineError(message: _error!),
                                ],
                                const SizedBox(height: 16),
                                AccessButton(
                                  label: 'Entrar',
                                  busy: _sending,
                                  onPressed: _submit,
                                ),
                                const SizedBox(height: 4),
                                TextButton(
                                  onPressed: () => context.push(
                                    '/acceso/recuperar',
                                    extra: _email.text.trim().toLowerCase(),
                                  ),
                                  child: const UiText(
                                    '¿Olvidaste tu contraseña o aún no tienes una?',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 13),
                                  ),
                                ),
                                // Signing up waits at the foot when there is room.
                                const Spacer(),
                                const SizedBox(height: 8),
                                const UiText(
                                  '¿Primera vez en UPC-X?',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: upcxMuted,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                OutlinedButton(
                                  onPressed: () =>
                                      context.push('/acceso/registro'),
                                  child: const UiText('Crear cuenta'),
                                ),
                                const SizedBox(height: 4),
                                TextButton(
                                  onPressed: () => context.push('/terminos'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: upcxMuted,
                                  ),
                                  child: const UiText(
                                    'Información de uso y privacidad',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
