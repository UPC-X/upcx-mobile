import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/analytics/analytics_controller.dart';
import '../../core/l10n/locale_controller.dart';
import '../../core/theme/upcx_theme.dart';

/// US51 and US52: the student reads what is measured, decides, and can leave
/// at any time without losing anything.
class MeasurementScreen extends StatefulWidget {
  const MeasurementScreen({super.key});

  @override
  State<MeasurementScreen> createState() => _MeasurementScreenState();
}

class _MeasurementScreenState extends State<MeasurementScreen> {
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(context.read<AnalyticsController>().ensureLoaded());
  }

  Future<void> _decide(bool consent) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await context.read<AnalyticsController>().decide(consent);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final consent = context.watch<AnalyticsController>().consent;
    return Scaffold(
      appBar: AppBar(title: const UiText('Mejorar UPC-X con tu uso')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(upcxGutter),
          children: [
            const UiText(
              'Si participas, UPC-X registra acciones como buscar, ver un aviso, guardarlo, escribir, acordar o cerrar una entrega, para saber qué partes del producto funcionan. Nunca registra el texto de tus búsquedas o mensajes, tus fotos, tu correo, tu nombre ni tu teléfono. Los datos se guardan con una clave seudónima, no anónima, y se borran 30 días después de cerrar el análisis.',
              style: TextStyle(height: 1.4),
            ),
            const SizedBox(height: 16),
            if (consent == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              UiText(
                consent
                    ? 'Participas en la medición.'
                    : 'No participas en la medición.',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              if (consent) ...[
                OutlinedButton(
                  onPressed: _busy ? null : () => _decide(false),
                  child: const UiText('Dejar de participar'),
                ),
                const SizedBox(height: 8),
                const UiText(
                  'Al dejar de participar no se registra nada más y se olvida tu clave; tu cuenta y tus conversaciones siguen igual.',
                  style: TextStyle(color: upcxMuted, height: 1.4),
                ),
              ] else
                FilledButton(
                  onPressed: _busy ? null : () => _decide(true),
                  child: const UiText('Participar'),
                ),
            ],
            if (_failed) ...[
              const SizedBox(height: 12),
              const UiText(
                'No se pudo guardar tu decisión. Intenta nuevamente.',
                style: TextStyle(color: upcxGranate),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
