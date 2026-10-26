import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'locale_controller.dart';

class LanguageSelector extends StatelessWidget {
  const LanguageSelector({super.key});
  @override
  Widget build(BuildContext context) {
    final locales = context.watch<LocaleController>();
    return DropdownButtonFormField<String>(
      initialValue: locales.locale.languageCode,
      key: ValueKey(locales.locale.languageCode),
      decoration: localizedInputDecoration(context, labelText: 'Idioma'),
      items: const [
        DropdownMenuItem(value: 'es', child: Text('Español')),
        DropdownMenuItem(value: 'en', child: Text('English')),
      ],
      onChanged: (value) {
        if (value != null) locales.setLanguage(value);
      },
    );
  }
}
