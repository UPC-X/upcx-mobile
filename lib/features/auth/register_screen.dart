import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/l10n/locale_controller.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/inline_error.dart';
import 'auth_fields.dart';
import 'verify_code_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _accepted = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    if (!_accepted) {
      setState(() {
        _error = 'Acepta los términos de uso para crear tu cuenta.';
      });
      return;
    }
    final email = _email.text.trim().toLowerCase();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final challengeId = await context.read<SessionController>().register(
        name: _name.text.trim(),
        email: email,
        password: _password.text,
      );
      if (!mounted) return;
      context.push(
        '/acceso/verificar',
        extra: VerifyArgs(
          challengeId: challengeId,
          email: email,
          password: _password.text,
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = userMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: SafeArea(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: AutofillGroup(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UiText('Crea tu cuenta', style: displayStyle(size: 30)),
                const SizedBox(height: 12),
                const UiText(
                  'Solo te enviaremos un código para comprobar que este correo es tuyo. Después entras con tu contraseña.',
                  style: TextStyle(color: upcxMuted, fontSize: 15, height: 1.4),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  inputFormatters: [LengthLimitingTextInputFormatter(80)],
                  decoration: localizedInputDecoration(
                    context,
                    labelText: 'Nombre',
                  ),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? translate('Ingresa tu nombre.')
                      : null,
                ),
                const SizedBox(height: 16),
                EmailField(controller: _email),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _password,
                  label: 'Contraseña',
                  helperText: 'Al menos 12 caracteres.',
                  validator: newPasswordError,
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _confirmation,
                  label: 'Repite la contraseña',
                  textInputAction: TextInputAction.done,
                  validator: (value) => value == _password.text
                      ? null
                      : translate('Las contraseñas no coinciden.'),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: _accepted,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                          _accepted = value ?? false;
                        }),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const UiText('Acepto los términos de uso vigentes'),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => context.push('/terminos'),
                    child: const UiText('Información de uso y privacidad'),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  InlineError(message: _error!),
                ],
                const SizedBox(height: 16),
                AccessButton(
                  label: 'Crear cuenta',
                  busy: _busy,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
