import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/upcx_theme.dart';
import 'locale_controller.dart';

/// Both languages at a glance and one tap away, under their own names.
///
/// The track looks small on purpose; each option still takes a full finger.
/// It needs a bounded width, so a tight row can make it give way.
class LanguageSelector extends StatelessWidget {
  const LanguageSelector({super.key, this.onDark = false});

  /// For the access hero, where it sits on the dark gradient.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final locales = context.watch<LocaleController>();
    return Semantics(
      container: true,
      label: translate('Idioma'),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            top: 7,
            bottom: 7,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: onDark ? Colors.white12 : upcxCream,
                border: Border.all(color: onDark ? Colors.white24 : upcxLine),
                borderRadius: BorderRadius.circular(upcxRadiusChip),
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: _option(locales, 'es', 'Español')),
              Flexible(child: _option(locales, 'en', 'English')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _option(LocaleController locales, String code, String name) {
    final selected = locales.locale.languageCode == code;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => locales.setLanguage(code),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(upcxRadiusBadge),
            ),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected
                    ? upcxGranate
                    : onDark
                    ? upcxHeroSoft
                    : upcxMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
