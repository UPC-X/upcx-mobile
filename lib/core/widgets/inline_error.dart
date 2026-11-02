import '../l10n/locale_controller.dart';

import 'package:flutter/material.dart';

import '../theme/upcx_theme.dart';

class InlineError extends StatelessWidget {
  const InlineError({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: upcxRose,
      borderRadius: BorderRadius.circular(upcxRadiusControl),
    ),
    child: UiText(
      message,
      style: const TextStyle(color: upcxGranateDeep, height: 1.4),
    ),
  );
}
