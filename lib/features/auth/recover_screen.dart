import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/l10n/locale_controller.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/inline_error.dart';
import 'auth_fields.dart';

/// Recovers access, and is also how an account without a password creates one.
class RecoverScreen extends StatefulWidget {
  const RecoverScreen({super.key, this.email = ''});

  final String email;

  @override
  State<RecoverScreen> createState() => _RecoverScreenState();
}

class _RecoverScreenState extends State<RecoverScreen> {
  final _emailForm = GlobalKey<FormState>();
  final _passwordForm = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  String? _challengeId;
  String _sentTo = '';

  /// The code is spent once the password is saved, so a failed sign-in right
  /// after it retries only the sign-in.
  bool _saved = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy || !(_emailForm.currentState?.validate() ?? false)) return;
    final email = _email.text.trim().toLowerCase();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final challengeId = await context
          .read<SessionController>()
          .requestRecovery(email);
      if (!mounted) return;
      setState(() {
        _challengeId = challengeId;
        _sentTo = email;
      });
    } catch (error) {
      if (mounted) setState(() => _error = userMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _resend() async {
    if (_busy) return false;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final challengeId = await context
          .read<SessionController>()
          .requestRecovery(_sentTo);
      if (!mounted) return false;
      setState(() => _challengeId = challengeId);
      return true;
    } catch (error) {
      if (mounted) setState(() => _error = userMessage(error));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final code = _code.text.trim();
    final validForm = _passwordForm.currentState?.validate() ?? false;
    if (!_saved && !sixDigits.hasMatch(code)) {
      setState(() => _error = 'Ingresa los 6 dígitos del código.');
      return;
    }
    if (!validForm) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final session = context.read<SessionController>();
    try {
      if (!_saved) {
        await session.resetPassword(_challengeId!, code, _password.text);
        _saved = true;
      }
      // Once signed in, the router moves this screen to the catalog.
      await session.signIn(_sentTo, _password.text);
    } catch (error) {
      if (mounted) setState(() => _error = userMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _changeEmail() => setState(() {
    _challengeId = null;
    _code.clear();
    _error = null;
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: SafeArea(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UiText(
              'Crea o recupera tu contraseña',
              style: displayStyle(size: 30),
            ),
            const SizedBox(height: 12),
            if (_challengeId == null) ..._emailStep() else ..._passwordStep(),
          ],
        ),
      ),
    ),
  );

  List<Widget> _emailStep() => [
    const UiText(
      'Te enviaremos un código para que elijas una contraseña. Al guardarla se cerrarán tus sesiones en otros dispositivos.',
      style: _intro,
    ),
    const SizedBox(height: 24),
    Form(
      key: _emailForm,
      child: EmailField(
        controller: _email,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _send(),
      ),
    ),
    if (_error != null) ...[
      const SizedBox(height: 16),
      InlineError(message: _error!),
    ],
    const SizedBox(height: 24),
    AccessButton(label: 'Enviar código', busy: _busy, onPressed: _send),
  ];

  List<Widget> _passwordStep() => [
    UiText(
      'Si $_sentTo tiene cuenta, le enviamos un código de 6 dígitos. Vence en 10 minutos.',
      style: _intro,
    ),
    const SizedBox(height: 8),
    const UiText(
      'Si no lo ves, revisa tu carpeta de spam antes de pedir otro.',
      style: _intro,
    ),
    const SizedBox(height: 24),
    CodeField(controller: _code, autofocus: true),
    const SizedBox(height: 16),
    AutofillGroup(
      child: Form(
        key: _passwordForm,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PasswordField(
              controller: _password,
              label: 'Contraseña nueva',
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
              onSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
    ),
    if (_error != null) ...[
      const SizedBox(height: 16),
      InlineError(message: _error!),
    ],
    const SizedBox(height: 24),
    AccessButton(label: 'Guardar y entrar', busy: _busy, onPressed: _save),
    const SizedBox(height: 12),
    ResendCodeButton(enabled: !_busy && !_saved, onResend: _resend),
    Center(
      child: TextButton(
        onPressed: _busy || _saved ? null : _changeEmail,
        child: const UiText('Cambiar correo'),
      ),
    ),
  ];

  static const _intro = TextStyle(color: upcxMuted, fontSize: 15, height: 1.4);
}
