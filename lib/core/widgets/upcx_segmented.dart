import '../l10n/locale_controller.dart';

import 'package:flutter/material.dart';

import '../theme/upcx_theme.dart';

/// The grey track with one white selected option, used for types and filters.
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

  /// Gap between the track and the white pill; still part of the touch area.
  static const _inset = 4.0;

  static const _textStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final locale = Localizations.localeOf(context);
      final labelStyle = DefaultTextStyle.of(context).style.merge(_textStyle);
      final optionWidth = constraints.maxWidth / labels.length - _inset * 2;
      final stacked = labels.any((label) {
        final painter = TextPainter(
          text: TextSpan(text: translate(label), style: labelStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: locale,
        )..layout();
        final requiredWidth = painter.width + (icons == null ? 0 : 20);
        painter.dispose();
        return requiredWidth > optionWidth;
      });
      final options = [
        for (var i = 0; i < labels.length; i++)
          Semantics(
            button: true,
            selected: i == selected,
            child: InkWell(
              onTap: () => onChanged(i),
              child: Padding(
                padding: const EdgeInsets.all(_inset),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: EdgeInsets.symmetric(
                    horizontal: stacked ? 8 : 0,
                    vertical: 8,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == selected ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(upcxRadiusBadge),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icons != null) ...[
                        Icon(
                          icons![i],
                          size: 16,
                          color: i == selected ? upcxGranate : upcxMuted,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: UiText(
                          labels[i],
                          maxLines: stacked ? null : 1,
                          overflow: stacked
                              ? TextOverflow.clip
                              : TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: _textStyle.copyWith(
                            color: i == selected ? upcxGranate : upcxInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ];
      return Material(
        color: upcxSand,
        borderRadius: BorderRadius.circular(upcxRadiusControl),
        clipBehavior: Clip.antiAlias,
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
