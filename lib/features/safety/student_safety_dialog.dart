import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/l10n/locale_controller.dart';
import '../../core/theme/upcx_theme.dart';

const personReportReasons = <String, String>{
  'harassment': 'Acoso',
  'threats': 'Amenazas',
  'fraud': 'Estafa o intento de estafa',
  'spam': 'Mensajes no deseados',
  'inappropriate': 'Contenido inapropiado',
  'other': 'Otro motivo',
};
const reportDetailLimit = 1000;

/// Reports or blocks one person; both may be done in the same visit.
/// [onBlockChanged] runs as soon as the API records the change, so the screen
/// below already shows it when the dialog closes.
Future<void> showStudentSafety(
  BuildContext context, {
  required String studentId,
  required String name,
  required bool blocked,
  required ValueChanged<bool> onBlockChanged,
  String? conversationId,
  String? messageId,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => StudentSafetyDialog(
    studentId: studentId,
    name: name,
    blocked: blocked,
    onBlockChanged: onBlockChanged,
    conversationId: conversationId,
    messageId: messageId,
  ),
);

class StudentSafetyDialog extends StatefulWidget {
  const StudentSafetyDialog({
    super.key,
    required this.studentId,
    required this.name,
    required this.blocked,
    required this.onBlockChanged,
    this.conversationId,
    this.messageId,
  });

  final String studentId;
  final String name;
  final bool blocked;
  final ValueChanged<bool> onBlockChanged;
  final String? conversationId;
  final String? messageId;

  @override
  State<StudentSafetyDialog> createState() => _StudentSafetyDialogState();
}

class _StudentSafetyDialogState extends State<StudentSafetyDialog> {
  final _detail = TextEditingController();
  late bool _blocked = widget.blocked;
  String _reason = personReportReasons.keys.first;
  bool _busy = false;
  String? _receipt;
  String? _reportError;
  String? _blockError;

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  Future<void> _report() async {
    if (_busy || _receipt != null) return;
    final detail = _detail.text.trim();
    setState(() {
      _busy = true;
      _reportError = null;
    });
    try {
      final data = await context.read<UpcxApi>().call(
        '/students/${widget.studentId}/reports',
        method: 'POST',
        body: {
          'reason': _reason,
          if (detail.isNotEmpty) 'detail': detail,
          'conversationId': ?widget.conversationId,
          if (widget.conversationId != null) 'messageId': ?widget.messageId,
        },
      );
      if (mounted) setState(() => _receipt = (data as Map)['id'] as String);
    } catch (error) {
      if (mounted) setState(() => _reportError = userMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleBlock() async {
    if (_busy) return;
    final next = !_blocked;
    setState(() {
      _busy = true;
      _blockError = null;
    });
    try {
      await context.read<UpcxApi>().setBlocked(widget.studentId, blocked: next);
      widget.onBlockChanged(next);
      if (mounted) setState(() => _blocked = next);
    } catch (error) {
      if (mounted) setState(() => _blockError = userMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.name;
    final reported = _receipt != null;
    const help = TextStyle(fontSize: 13, height: 1.5);
    const failure = TextStyle(color: upcxGranateDeep, fontSize: 13);
    final heading = Theme.of(context).textTheme.titleMedium;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: UiText('Reportar o bloquear a $name'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UiText('Reportar', style: heading),
            const SizedBox(height: 8),
            const UiText(
              'El reporte queda registrado para su revisión. No aplica una sanción automática ni avisa a la persona reportada. Si temes por tu seguridad, acude a la seguridad del campus o a las autoridades.',
              style: help,
            ),
            if (widget.messageId != null) ...[
              const SizedBox(height: 8),
              const UiText(
                'El reporte incluirá este mensaje como referencia.',
                style: TextStyle(color: upcxMuted, fontSize: 13),
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              borderRadius: BorderRadius.circular(upcxRadiusControl),
              style: upcxFieldText,
              initialValue: _reason,
              isExpanded: true,
              decoration: localizedInputDecoration(
                context,
                contentPadding: upcxDropdownPadding,
                labelText: 'Motivo',
              ),
              items: [
                for (final entry in personReportReasons.entries)
                  DropdownMenuItem(
                    value: entry.key,
                    child: UiText(entry.value),
                  ),
              ],
              onChanged: _busy || reported
                  ? null
                  : (value) => setState(() => _reason = value ?? _reason),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _detail,
              enabled: !_busy && !reported,
              maxLength: reportDetailLimit,
              minLines: 2,
              maxLines: 4,
              decoration: localizedInputDecoration(
                context,
                labelText: 'Detalle (opcional)',
              ),
            ),
            if (_reportError != null) ...[
              UiText(_reportError!, style: failure),
              const SizedBox(height: 8),
            ],
            if (reported) ...[
              Semantics(
                liveRegion: true,
                child: UiText(
                  'Recibimos tu reporte. Número de recepción: $_receipt.',
                  style: help,
                ),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton(
              onPressed: _busy || reported ? null : _report,
              child: const UiText('Enviar reporte'),
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 16),
            UiText('Bloquear', style: heading),
            const SizedBox(height: 8),
            UiText(
              _blocked
                  ? 'Bloqueaste a $name. Puedes levantar el bloqueo cuando quieras.'
                  : 'Ninguno de los dos podrá escribirse, iniciar conversaciones ni proponer o aceptar acuerdos, y sus avisos dejarán de aparecer en el catálogo del otro. El historial sigue visible y un acuerdo abierto aún se puede cancelar, confirmar o cerrar. No le avisamos a $name.',
              style: help,
            ),
            if (_blockError != null) ...[
              const SizedBox(height: 8),
              UiText(_blockError!, style: failure),
            ],
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _busy ? null : _toggleBlock,
              child: UiText(
                _blocked ? 'Desbloquear a $name' : 'Bloquear a $name',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const UiText('Cerrar'),
          ),
        ],
      ),
    );
  }
}
