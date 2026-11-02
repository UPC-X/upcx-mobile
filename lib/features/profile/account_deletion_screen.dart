import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/l10n/locale_controller.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/inline_error.dart';

/// Explains what deleting the account does and confirms it with a code sent
/// to the student's email. The router leaves this screen when the session ends.
class AccountDeletionScreen extends StatefulWidget {
  const AccountDeletionScreen({super.key});

  @override
  State<AccountDeletionScreen> createState() => _AccountDeletionScreenState();
}

class _AccountDeletionScreenState extends State<AccountDeletionScreen> {
  final _code = TextEditingController();
  late final String _email;
  String? _challengeId;
  bool _busy = false;
  bool _openDeals = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Closing the session clears the student while this screen animates away.
    _email = context.read<SessionController>().me?.email ?? '';
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (_busy) return;
    _start();
    try {
      final challengeId = await context
          .read<SessionController>()
          .requestDeletionCode();
      if (mounted) {
        setState(() {
          _challengeId = challengeId;
          _code.clear();
        });
      }
    } catch (error) {
      _fail(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    if (_busy) return;
    final code = _code.text.trim();
    if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
      setState(() => _error = 'Ingresa los 6 dígitos del código.');
      return;
    }
    _start();
    try {
      await context.read<SessionController>().deleteAccount(
        _challengeId!,
        code,
      );
    } catch (error) {
      _fail(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _start() => setState(() {
    _busy = true;
    _error = null;
    _openDeals = false;
  });

  void _fail(Object error) {
    if (!mounted) return;
    setState(() {
      _error = userMessage(error);
      _openDeals = error is ApiException && error.code == 'account.open_deals';
    });
  }

  @override
  Widget build(BuildContext context) {
    final asking = _challengeId != null;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const UiText('Eliminar mi cuenta')),
        body: SafeArea(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(upcxGutter, 4, upcxGutter, 16),
            children: [
              const UiText(
                'Se cierra tu cuenta y se retiran tus avisos en oferta. No se puede deshacer.',
                style: TextStyle(height: 1.5),
              ),
              const SizedBox(height: 16),
              const _Section(
                title: 'Qué se borra',
                body: 'Tu nombre, correo, contraseña, datos de perfil y número de pago; tus sesiones y códigos; tus favoritos, notificaciones y bloqueos. Tus avisos en oferta se retiran y sus fotos se borran.',
              ),
              const _Section(
                title: 'Qué se conserva',
                body: 'A nombre de «Cuenta eliminada» y con el contenido que escribiste o adjuntaste, porque también son el registro de la otra persona: conversaciones y mensajes, acuerdos cerrados, avisos vendidos, comprobantes, reseñas, reportes y solicitudes de soporte. Su plazo de conservación aún está pendiente de aprobación.',
              ),
              if (asking) ...[
                UiText(
                  'Enviamos un código de 6 dígitos a $_email. Vence en 10 minutos.',
                  style: const TextStyle(height: 1.5),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _code,
                  enabled: !_busy,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  autofillHints: const [AutofillHints.oneTimeCode],
                  onSubmitted: (_) => _confirm(),
                  decoration: localizedInputDecoration(
                    context,
                    labelText: 'Código de 6 dígitos',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_error != null) ...[
                InlineError(message: _error!),
                const SizedBox(height: 12),
              ],
              if (_openDeals) ...[
                OutlinedButton(
                  onPressed: () => context.go('/chats'),
                  child: const UiText('Ir a mis conversaciones'),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton(
                onPressed: _busy ? null : (asking ? _confirm : _requestCode),
                child: _busy
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : UiText(
                        asking
                            ? 'Eliminar definitivamente'
                            : 'Enviar código a mi correo',
                      ),
              ),
              if (asking)
                TextButton(
                  onPressed: _busy ? null : _requestCode,
                  child: const UiText('Enviar otro código'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: UiText(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        const SizedBox(height: 6),
        UiText(body, style: const TextStyle(color: upcxMuted, height: 1.5)),
      ],
    ),
  );
}
