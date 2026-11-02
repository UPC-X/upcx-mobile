import '../../core/l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/inline_error.dart';
import 'auth_fields.dart';

class VerifyArgs {
  const VerifyArgs({
    required this.challengeId,
    required this.email,
    required this.password,
  });

  final String challengeId;
  final String email;

  /// Kept in memory only, to sign in right after the code proves the mailbox.
  final String password;
}

/// The one email a student needs: the code that proves the mailbox is theirs.
class VerifyCodeScreen extends StatefulWidget {
  const VerifyCodeScreen({super.key, required this.args});

  final VerifyArgs args;

  @override
  State<VerifyCodeScreen> createState() => _VerifyCodeScreenState();
}

class _VerifyCodeScreenState extends State<VerifyCodeScreen> {
  final _code = TextEditingController();
  late String _challengeId = widget.args.challengeId;

  /// The code is spent once it matches, so a failed sign-in right after it
  /// retries only the sign-in.
  bool _confirmed = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_busy) return;
    final code = _code.text.trim();
    if (!_confirmed && !sixDigits.hasMatch(code)) {
      setState(() {
        _error = 'Ingresa los 6 dígitos del código.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final session = context.read<SessionController>();
    try {
      if (!_confirmed) {
        await session.confirmEmail(_challengeId, code);
        _confirmed = true;
      }
      // Once signed in, the router moves this screen to the catalog.
      await session.signIn(widget.args.email, widget.args.password);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = userMessage(error);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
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
          .resendConfirmation(widget.args.email, _challengeId);
      if (!mounted) return false;
      setState(() {
        _challengeId = challengeId;
      });
      return true;
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = userMessage(error);
        });
      }
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const intro = TextStyle(color: upcxMuted, fontSize: 15, height: 1.4);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              UiText('Revisa tu correo', style: displayStyle(size: 30)),
              const SizedBox(height: 12),
              UiText(
                'Enviamos un código de 6 dígitos a ${widget.args.email}. Vence en 10 minutos.',
                style: intro,
              ),
              const SizedBox(height: 8),
              const UiText(
                'Si no lo ves, revisa tu carpeta de spam antes de pedir otro.',
                style: intro,
              ),
              const SizedBox(height: 28),
              CodeField(
                controller: _code,
                autofocus: true,
                onSubmitted: (_) => _verify(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                InlineError(message: _error!),
              ],
              const SizedBox(height: 24),
              AccessButton(
                label: 'Verificar y entrar',
                busy: _busy,
                onPressed: _verify,
              ),
              const SizedBox(height: 12),
              ResendCodeButton(
                enabled: !_busy && !_confirmed,
                onResend: _resend,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
