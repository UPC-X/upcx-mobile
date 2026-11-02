import '../../core/l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/l10n/language_selector.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/inline_error.dart';
import 'verify_code_screen.dart';

class _AccountDeletedNotice extends StatelessWidget {
  const _AccountDeletedNotice();

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: upcxTealSoft,
        borderRadius: BorderRadius.circular(14),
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
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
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
      final challengeId = await context.read<SessionController>().requestCode(
        email,
      );
      if (!mounted) {
        return;
      }
      context.push(
        '/acceso/verificar',
        extra: VerifyArgs(challengeId: challengeId, email: email),
      );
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
            600 * MediaQuery.textScalerOf(context).scale(1);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          children: [
            Container(
              width: double.infinity,
              color: upcxGranate,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    compact ? 12 : 32,
                    24,
                    compact ? 12 : 36,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const UiText(
                        'UPC-X',
                        style: TextStyle(
                          color: Colors.white70,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                      if (!compact) ...[
                        const SizedBox(height: 20),
                        UiText(
                          'Tu campus. Más posibilidades.',
                          style: displayStyle(size: 34, color: Colors.white),
                        ),
                        const SizedBox(height: 12),
                        const UiText(
                          'Compra, vende y contrata con otros estudiantes de tu campus.',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 15,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const LanguageSelector(),
                      const SizedBox(height: 20),
                      if (accountDeleted) ...[
                        const _AccountDeletedNotice(),
                        const SizedBox(height: 20),
                      ],
                      UiText(
                        'Ingresa con tu correo UPC',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.done,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: localizedInputDecoration(
                          context,
                          labelText: 'Correo institucional',
                          hintText: 'nombre@upc.edu.pe',
                        ),
                        validator: (value) {
                          final email = (value ?? '').trim().toLowerCase();
                          if (email.isEmpty) {
                            return translate(
                              'Ingresa tu correo institucional.',
                            );
                          }
                          if (!RegExp(r'^[^\s@]+@upc\.edu\.pe$')
                              .hasMatch(email)) {
                            return translate('Usa un correo @upc.edu.pe.');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 8),
                      const UiText(
                        'Te enviaremos un código de 6 dígitos a tu correo.',
                        style: TextStyle(color: upcxMuted, fontSize: 13),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        InlineError(message: _error!),
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _sending ? null : _submit,
                        child: _sending
                            ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: Colors.white,
                                ),
                              )
                            : const UiText('Enviar código'),
                      ),
                      const SizedBox(height: 16),
                      const UiText(
                        'Sin contraseña: entras con el código que llega a tu correo.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: upcxMuted, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => context.push('/terminos'),
                        child: const UiText('Información de uso y privacidad'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
