import '../l10n/locale_controller.dart';

import 'package:flutter/material.dart';

import '../theme/upcx_theme.dart';

/// The grey pill with one white selected option, used for types and filters.
class UpcxSegmented extends StatelessWidget {
  const UpcxSegmented({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.icons,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  final List<IconData>? icons;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final locale = Localizations.localeOf(context);
      final labelStyle = DefaultTextStyle.of(context).style
          .merge(const TextStyle(fontWeight: FontWeight.w700));
      final optionWidth = (constraints.maxWidth - 8) / labels.length;
      final stacked = labels.any((label) {
        final painter = TextPainter(
          text: TextSpan(text: translate(label), style: labelStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: locale,
        )..layout();
        final requiredWidth = painter.width + (icons == null ? 0 : 24);
        painter.dispose();
        return requiredWidth > optionWidth;
      });
      final options = [
        for (var i = 0; i < labels.length; i++)
          Semantics(
            button: true,
            selected: i == selected,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                constraints: const BoxConstraints(minHeight: 48),
                padding: EdgeInsets.symmetric(
                  horizontal: stacked ? 12 : 0,
                  vertical: 12,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: i == selected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icons != null) ...[
                      Icon(
                        icons![i],
                        size: 18,
                        color: i == selected ? upcxGranate : upcxMuted,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: UiText(
                        labels[i],
                        maxLines: stacked ? null : 1,
                        overflow: stacked
                            ? TextOverflow.clip
                            : TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: i == selected ? upcxGranate : upcxInk,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ];
      return Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: upcxSand,
          borderRadius: BorderRadius.circular(18),
        ),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: options,
              )
            : Row(
                children: [
                  for (final option in options) Expanded(child: option),
                ],
              ),
      );
    },
  );
}
