import '../../core/l10n/locale_controller.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/inline_error.dart';

class VerifyArgs {
  const VerifyArgs({required this.challengeId, required this.email});

  final String challengeId;
  final String email;
}

class VerifyCodeScreen extends StatefulWidget {
  const VerifyCodeScreen({super.key, required this.args});

  final VerifyArgs args;

  @override
  State<VerifyCodeScreen> createState() => _VerifyCodeScreenState();
}

class _VerifyCodeScreenState extends State<VerifyCodeScreen> {
  static const _resendSeconds = 60;

  final _code = TextEditingController();
  late String _challengeId = widget.args.challengeId;
  Timer? _timer;
  int _cooldown = _resendSeconds;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldown = _resendSeconds;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _cooldown <= 1) {
        timer.cancel();
        if (mounted) {
          setState(() {
            _cooldown = 0;
          });
        }
        return;
      }
      setState(() {
        _cooldown--;
      });
    });
  }

  Future<void> _verify() async {
    if (_busy) return;
    final code = _code.text.trim();
    if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
      setState(() {
        _error = 'Ingresa los 6 dígitos del código.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Once signed in, the router moves this screen to the catalog.
      await context.read<SessionController>().verifyCode(_challengeId, code);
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

  Future<void> _resend() async {
    if (_busy || _cooldown > 0) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final challengeId = await context.read<SessionController>().requestCode(
        widget.args.email,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _challengeId = challengeId;
        _startCooldown();
      });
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

  @override
  Widget build(BuildContext context) {
    final canResend = !_busy && _cooldown == 0;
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
                style: const TextStyle(
                  color: upcxMuted,
                  fontSize: 15,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),
              TextField(
                controller: _code,
                autofocus: true,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                autofillHints: const [AutofillHints.oneTimeCode],
                onSubmitted: (_) => _verify(),
                style: displayStyle(size: 30).copyWith(letterSpacing: 10),
                decoration: localizedInputDecoration(
                  context,
                  labelText: 'Código de verificación',
                  counterText: '',
                  hintText: '000000',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                InlineError(message: _error!),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : _verify,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : const UiText('Verificar y entrar'),
              ),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: canResend ? _resend : null,
                  child: UiText(
                    _cooldown > 0
                        ? 'Reenviar código en $_cooldown s'
                        : 'Reenviar código',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
