import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/l10n/locale_controller.dart';
import '../../core/models/models.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';

bool validPaymentPhone(String? phone) =>
    phone != null && RegExp(r'^[0-9]{9}$').hasMatch(phone);

String? paymentPhoneError(String text, {String? original}) {
  final value = text.trim();
  if (value.isEmpty || value == original || validPaymentPhone(value)) {
    return null;
  }
  return 'Ingresa un número de 9 dígitos.';
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final Profile _original = context.read<SessionController>().me!;
  late final _name = TextEditingController(text: _original.name);
  late final _career = TextEditingController(text: _original.career);
  late final _cycle = TextEditingController(text: _original.cycle);
  late final _phone = TextEditingController(text: _original.paymentPhone);
  late String? _campus = _original.campus;
  late final Future<Meta> _meta = context
      .read<UpcxApi>()
      .call('/meta')
      .then((data) => Meta.fromJson(Map<String, dynamic>.from(data as Map)));
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _career.dispose();
    _cycle.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<SessionController>().updateProfile({
        'name': _name.text.trim(),
        'campus': _campus,
        'career': _career.text.trim(),
        'cycle': _cycle.text.trim(),
        'paymentPhone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        'language': context.read<LocaleController>().locale.languageCode,
      });
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = userMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const UiText('Editar perfil')),
    body: SafeArea(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(upcxGutter),
          children: [
            TextFormField(
              controller: _name,
              maxLength: 80,
              decoration: localizedInputDecoration(
                context,
                labelText: 'Nombre',
                counterText: '',
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? translate('Escribe tu nombre.')
                  : null,
            ),
            const SizedBox(height: 12),
            FutureBuilder<Meta>(
              future: _meta,
              builder: (context, snapshot) {
                final campuses =
                    snapshot.data?.campuses ??
                    (_campus == null ? <String>[] : [_campus!]);
                return DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(upcxRadiusControl),
                  style: upcxFieldText,
                  initialValue: _campus,
                  decoration: localizedInputDecoration(
                    context,
                    contentPadding: upcxDropdownPadding,
                    labelText: 'Campus',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: UiText('Sin especificar'),
                    ),
                    for (final campus in campuses)
                      DropdownMenuItem(value: campus, child: UiText(campus)),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => _campus = value == '' ? null : value,
                );
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _career,
              maxLength: 80,
              decoration: localizedInputDecoration(
                context,
                labelText: 'Carrera',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _cycle,
              maxLength: 20,
              decoration: localizedInputDecoration(
                context,
                labelText: 'Ciclo',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              maxLength: 20,
              decoration: localizedInputDecoration(
                context,
                labelText: 'Número de cobro',
                counterText: '',
                helperText: 'Es privado. Solo se envía al chat cuando eliges compartirlo.',
              ),
              validator: (value) {
                final error = paymentPhoneError(
                  value ?? '',
                  original: _original.paymentPhone,
                );
                return error == null ? null : translate(error);
              },
            ),
            if (_original.paymentPhone != null &&
                !validPaymentPhone(_original.paymentPhone))
              const UiText(
                'Tu número anterior se conserva, pero debes actualizarlo a 9 dígitos antes de compartirlo.',
              ),
            if (_error != null) UiText(_error!),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: UiText(_saving ? 'Guardando…' : 'Guardar cambios'),
            ),
          ],
        ),
      ),
    ),
  );
}
