import '../../core/l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/theme/upcx_theme.dart';

const supportSubjectLimit = 100;
const supportBodyLimit = 2000;

/// Local checks that match the support ticket contract.
String? supportSubjectError(String value) {
  if (value.trim().isEmpty) return 'Escribe un asunto.';
  if (value.length > supportSubjectLimit) {
    return 'Usa hasta $supportSubjectLimit caracteres.';
  }
  if (value.contains('\n') || value.contains('\r')) {
    return 'Usa una sola línea.';
  }
  return null;
}

String? supportBodyError(String value) {
  if (value.trim().isEmpty) return 'Escribe el mensaje.';
  if (value.length > supportBodyLimit) {
    return 'Usa hasta $supportBodyLimit caracteres.';
  }
  return null;
}

String supportStatusLabel(String status) => switch (status) {
  'reviewing' => 'en revisión',
  'closed' => 'cerrada',
  _ => 'abierta',
};

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final _subject = TextEditingController();
  final _body = TextEditingController();
  String? _subjectError;
  String? _bodyError;
  String? _failure;
  String? _receiptId;
  String? _status;
  bool _sending = false;

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final subjectError = supportSubjectError(_subject.text);
    final bodyError = supportBodyError(_body.text);
    setState(() {
      _subjectError = subjectError;
      _bodyError = bodyError;
      _failure = null;
    });
    if (subjectError != null || bodyError != null || _sending) return;
    setState(() => _sending = true);
    try {
      final data = await context.read<UpcxApi>().call(
        '/support',
        method: 'POST',
        body: {'subject': _subject.text.trim(), 'body': _body.text.trim()},
      );
      if (!mounted) return;
      final receipt = Map<String, dynamic>.from(data as Map);
      setState(() {
        _receiptId = receipt['id'] as String;
        _status = receipt['status'] as String? ?? 'open';
      });
    } catch (error) {
      if (mounted) setState(() => _failure = userMessage(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final receiptId = _receiptId;
    return Scaffold(
      appBar: AppBar(title: const UiText('Soporte')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          UiText('Estamos para ayudarte.', style: displayStyle(size: 26)),
          const SizedBox(height: 8),
          const UiText(
            'No incluyas contraseñas, códigos ni datos financieros.',
            style: TextStyle(color: upcxMuted, height: 1.4),
          ),
          const SizedBox(height: 24),
          if (receiptId != null)
            UiText(
              'Consulta recibida. Tu número es $receiptId y el estado es ${supportStatusLabel(_status ?? 'open')}.',
              style: const TextStyle(height: 1.4),
            )
          else ...[
            TextField(
              controller: _subject,
              maxLength: supportSubjectLimit,
              textInputAction: TextInputAction.next,
              decoration: localizedInputDecoration(
                context,
                labelText: 'Asunto',
                errorText: _subjectError,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _body,
              maxLength: supportBodyLimit,
              minLines: 5,
              maxLines: 8,
              decoration: localizedInputDecoration(
                context,
                labelText: 'Mensaje',
                alignLabelWithHint: true,
                errorText: _bodyError,
              ),
            ),
            if (_failure != null) ...[
              const SizedBox(height: 12),
              UiText(_failure!, style: const TextStyle(color: upcxGranate)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _sending ? null : _send,
              child: UiText(_sending ? 'Enviando…' : 'Enviar consulta'),
            ),
          ],
          const SizedBox(height: 12),
          TextButton(
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/perfil'),
            child: const UiText('Volver'),
          ),
        ],
      ),
    );
  }
}
