import 'package:flutter/material.dart';

import '../../core/l10n/locale_controller.dart';
import '../../core/theme/upcx_theme.dart';

/// Public, offline information. This summary does not record legal consent.
class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  static const _sections = [
    (
      'La comunidad UPC-X',
      'UPC-X es un proyecto académico de RichStudent, no un servicio oficial de la UPC. Verificar un correo @upc.edu.pe confirma acceso a ese correo; no garantiza la conducta de otra persona.',
    ),
    (
      'Pagos y encuentros',
      'Los pagos se acuerdan fuera de UPC-X. La plataforma no procesa ni certifica transferencias. Una imagen adjunta no confirma un pago. Coordinen en un punto concurrido del campus y confirmen la entrega solo después de realizarla o recibirla.',
    ),
    (
      'Datos y visibilidad',
      'La app guarda tu perfil, avisos, fotos, favoritos, conversaciones, acuerdos, constancias, reseñas, reportes, bloqueos y solicitudes de soporte. El nombre y la reputación se muestran a otros estudiantes. Las fotos de avisos tienen una dirección pública; evita incluir datos sensibles.',
    ),
    (
      'Conversaciones y constancias privadas',
      'Los mensajes y las constancias solo están disponibles para quienes participan en la conversación. No adjuntes contraseñas, PIN, códigos de acceso ni documentos de identidad. Los puntos de encuentro son sugerencias, sin validación oficial de la universidad.',
    ),
    (
      'Reportar y bloquear',
      'Puedes reportar o bloquear a otra persona desde su perfil o desde la conversación. El reporte queda registrado para su revisión, sin sanción automática ni aviso a la persona reportada. Con un bloqueo, ninguno de los dos puede escribirse ni acordar, y el historial sigue visible.',
    ),
    (
      'Tu cuenta y soporte',
      'Desde Perfil puedes editar tus datos, consultar tus solicitudes de soporte, cerrar sesión y eliminar tu cuenta con un código enviado a tu correo. Un número de recepción confirma que se registró una consulta; no garantiza respuesta inmediata.',
    ),
    (
      'Información del piloto',
      'Este resumen explica las funciones actuales. La política definitiva de privacidad y uso está pendiente de aprobación, incluidos responsable, conservación y eliminación de datos. Este resumen informativo no sustituye los términos definitivos del servicio.',
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const UiText('Uso y privacidad')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(upcxGutter),
        children: [
          for (final (title, body) in _sections) ...[
            Semantics(
              header: true,
              child: UiText(
                title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 8),
            UiText(body, style: const TextStyle(height: 1.5)),
            const SizedBox(height: 16),
          ],
        ],
      ),
    ),
  );
}
