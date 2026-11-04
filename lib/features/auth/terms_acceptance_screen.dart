import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/l10n/locale_controller.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/inline_error.dart';

const termsAcceptancePath = '/terminos/aceptar';

/// Records the acceptance of the terms this build shows. Until then the API
/// still lets the student read and close what is open, so this can wait.
class TermsAcceptanceScreen extends StatefulWidget {
  const TermsAcceptanceScreen({super.key});

  @override
  State<TermsAcceptanceScreen> createState() => _TermsAcceptanceScreenState();
}

class _TermsAcceptanceScreenState extends State<TermsAcceptanceScreen> {
  static const _paragraphs = [
    'Lee la versión vigente antes de seguir. Mientras no la aceptes puedes leer, cerrar lo que ya tienes abierto, bloquear, reportar, pedir ayuda y eliminar tu cuenta.',
    'UPC-X es una plataforma para estudiantes de la UPC, orientada a facilitar la compra y venta de productos dentro de la comunidad universitaria.',
    'Los usuarios deben proporcionar información veraz, respetar a los demás integrantes de la comunidad y coordinar sus transacciones de manera responsable.',
    'UPC-X utiliza el correo institucional para verificar el acceso a la plataforma. Las publicaciones, conversaciones, acuerdos y valoraciones permiten facilitar la interacción entre estudiantes. UPC-X no procesa ni verifica pagos y no garantiza las transacciones realizadas entre usuarios.',
    'Consulta la información disponible sobre las condiciones de uso y el tratamiento de datos en Información de uso y privacidad.',
  ];

  bool _busy = false;
  bool _outdated = false;
  String? _error;

  Future<void> _accept() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<SessionController>().acceptTerms();
      if (mounted) _leave();
    } catch (error) {
      if (mounted) {
        setState(() {
          // This build shows text no longer in force: accepting it cannot work.
          _outdated =
              error is ApiException && error.code == 'terms.version_outdated';
          _error = userMessage(error);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _leave() => context.canPop() ? context.pop() : context.go('/inicio');

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(
        // Reached by a redirect, it may have no back arrow next to it.
        titleSpacing: upcxGutter,
        title: const UiText('Acepta los términos de uso'),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  upcxGutter,
                  4,
                  upcxGutter,
                  12,
                ),
                children: [
                  for (final paragraph in _paragraphs) ...[
                    UiText(paragraph, style: const TextStyle(height: 1.5)),
                    const SizedBox(height: 12),
                  ],
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => context.push('/terminos'),
                      child: const UiText('Información de uso y privacidad'),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(upcxGutter, 4, upcxGutter, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Next to the buttons: below the text it could stay out of view.
                  if (_error != null) ...[
                    InlineError(message: _error!),
                    const SizedBox(height: 12),
                  ],
                  if (!_outdated) ...[
                    FilledButton(
                      onPressed: _busy ? null : _accept,
                      child: _busy
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : const UiText('Acepto los términos'),
                    ),
                    const SizedBox(height: 8),
                  ],
                  TextButton(
                    onPressed: _busy ? null : _leave,
                    child: const UiText('Ahora no'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Stays above the navigation bar while the current terms await acceptance.
class TermsBanner extends StatelessWidget {
  const TermsBanner({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: upcxRose,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(upcxGutter, 8, 8, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: UiText(
              'Para publicar, contactar, escribir, acordar y reseñar, acepta los términos de uso vigentes.',
              style: TextStyle(
                color: upcxGranateDeep,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => context.push(termsAcceptancePath),
              child: const UiText('Revisar términos'),
            ),
          ),
        ],
      ),
    ),
  );
}
