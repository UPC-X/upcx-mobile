import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/locale_controller.dart';
import '../../core/theme/upcx_theme.dart';

final sixDigits = RegExp(r'^[0-9]{6}$');

/// The API accepts this range only: BCrypt reads at most 72 bytes.
String? newPasswordError(String? value) {
  final password = value ?? '';
  if (password.length < 12 || utf8.encode(password).length > 72) {
    return translate('La contraseña debe tener entre 12 y 72 caracteres.');
  }
  return null;
}

class EmailField extends StatelessWidget {
  const EmailField({
    super.key,
    required this.controller,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.emailAddress,
    autofillHints: const [AutofillHints.username, AutofillHints.email],
    textInputAction: textInputAction,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    onFieldSubmitted: onSubmitted,
    decoration: localizedInputDecoration(
      context,
      labelText: 'Correo institucional',
      hintText: 'nombre@upc.edu.pe',
    ),
    validator: (value) {
      final email = (value ?? '').trim().toLowerCase();
      if (email.isEmpty) return translate('Ingresa tu correo institucional.');
      if (!RegExp(r'^[^\s@]+@upc\.edu\.pe$').hasMatch(email)) {
        return translate('Usa un correo @upc.edu.pe.');
      }
      return null;
    },
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.validator,
    this.creating = true,
    this.helperText,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final FormFieldValidator<String> validator;

  /// Tells password managers whether to offer a new password or a saved one.
  final bool creating;
  final String? helperText;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: !_visible,
    enableSuggestions: false,
    autocorrect: false,
    autofillHints: [
      widget.creating ? AutofillHints.newPassword : AutofillHints.password,
    ],
    textInputAction: widget.textInputAction,
    onFieldSubmitted: widget.onSubmitted,
    validator: widget.validator,
    decoration: localizedInputDecoration(
      context,
      labelText: widget.label,
      helperText: widget.helperText,
      helperMaxLines: 2,
      suffixIcon: IconButton(
        tooltip: translate(
          _visible ? 'Ocultar contraseña' : 'Mostrar contraseña',
        ),
        icon: Icon(_visible ? Icons.visibility_off : Icons.visibility),
        onPressed: () => setState(() => _visible = !_visible),
      ),
    ),
  );
}

class CodeField extends StatelessWidget {
  const CodeField({
    super.key,
    required this.controller,
    this.autofocus = false,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    keyboardType: TextInputType.number,
    textAlign: TextAlign.center,
    maxLength: 6,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    autofillHints: const [AutofillHints.oneTimeCode],
    onSubmitted: onSubmitted,
    style: displayStyle(size: 30).copyWith(letterSpacing: 10),
    decoration: localizedInputDecoration(
      context,
      labelText: 'Código de verificación',
      counterText: '',
      hintText: '000000',
    ),
  );
}

/// Waits the minute the API requires between two codes of one account.
class ResendCodeButton extends StatefulWidget {
  const ResendCodeButton({
    super.key,
    required this.enabled,
    required this.onResend,
  });

  final bool enabled;

  /// Whether a new code went out: only then does the wait start over.
  final Future<bool> Function() onResend;

  @override
  State<ResendCodeButton> createState() => _ResendCodeButtonState();
}

class _ResendCodeButtonState extends State<ResendCodeButton> {
  static const _seconds = 60;

  Timer? _timer;
  int _cooldown = _seconds;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    _cooldown = _seconds;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _cooldown--;
        if (_cooldown <= 0) {
          _cooldown = 0;
          timer.cancel();
        }
      });
    });
  }

  Future<void> _resend() async {
    if (!await widget.onResend() || !mounted) return;
    setState(_start);
  }

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      onPressed: widget.enabled && _cooldown == 0 ? _resend : null,
      child: UiText(
        _cooldown > 0 ? 'Reenviar código en $_cooldown s' : 'Reenviar código',
      ),
    ),
  );
}

/// The main button of an access form, with its spinner while the request runs.
class AccessButton extends StatelessWidget {
  const AccessButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    child: busy
        ? const SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: Colors.white,
            ),
          )
        : UiText(label),
  );
}
