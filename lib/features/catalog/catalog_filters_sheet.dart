import '../../core/l10n/locale_controller.dart';

import 'package:flutter/material.dart';

import '../../core/models/models.dart';
import '../../core/theme/upcx_theme.dart';
import 'catalog_filters.dart';

class CatalogFiltersSheet extends StatefulWidget {
  const CatalogFiltersSheet({
    super.key,
    required this.current,
    required this.meta,
  });

  final CatalogFilters current;
  final Meta? meta;

  @override
  State<CatalogFiltersSheet> createState() => _CatalogFiltersSheetState();
}

class _CatalogFiltersSheetState extends State<CatalogFiltersSheet> {
  late String _campus = widget.current.campus;
  late String _category = widget.current.category;
  late String _condition = widget.current.condition;
  late String _type = widget.current.type;
  late String _sort = widget.current.sort;
  late final _minPrice = TextEditingController(
    text: _amountText(widget.current.minPrice),
  );
  late final _maxPrice = TextEditingController(
    text: _amountText(widget.current.maxPrice),
  );
  String? _priceError;

  @override
  void dispose() {
    _minPrice.dispose();
    _maxPrice.dispose();
    super.dispose();
  }

  void _apply() {
    final rawMin = _minPrice.text.trim();
    final rawMax = _maxPrice.text.trim();
    final min = _parseAmount(rawMin);
    final max = _parseAmount(rawMax);
    if ((rawMin.isNotEmpty && min == null) ||
        (rawMax.isNotEmpty && max == null)) {
      setState(() {
        _priceError = 'Usa solo números, por ejemplo 15 o 12.50.';
      });
      return;
    }
    if ((min ?? 0) < 0 || (max ?? 0) < 0) {
      setState(() {
        _priceError = 'El precio no puede ser negativo.';
      });
      return;
    }
    if (min != null && max != null && min > max) {
      setState(() {
        _priceError = 'El precio mínimo no puede ser mayor que el máximo.';
      });
      return;
    }
    Navigator.of(context).pop(
      CatalogFilters(
        query: widget.current.query,
        campus: _campus,
        category: _category,
        condition: _condition,
        type: _type,
        minPrice: min,
        maxPrice: max,
        sort: _sort,
      ),
    );
  }

  void _clear() {
    Navigator.of(context).pop(CatalogFilters(query: widget.current.query));
  }

  @override
  Widget build(BuildContext context) {
    final meta = widget.meta;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  upcxGutter,
                  0,
                  upcxGutter,
                  8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UiText('Filtros', style: displayStyle(size: 18)),
                    const SizedBox(height: 12),
                    if (meta == null)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 16),
                        child: UiText(
                          'Campus, categoría, condición y tipo no están disponibles por ahora.',
                          style: TextStyle(color: upcxMuted, height: 1.4),
                        ),
                      )
                    else ...[
                      _ChoiceGroup(
                        title: 'Campus',
                        options: meta.campuses,
                        labelOf: meta.label,
                        selected: _campus,
                        onSelected: (value) => setState(() => _campus = value),
                      ),
                      const SizedBox(height: 8),
                      _ChoiceGroup(
                        title: 'Categoría',
                        options: meta.categories,
                        labelOf: meta.label,
                        selected: _category,
                        onSelected: (value) =>
                            setState(() => _category = value),
                      ),
                      const SizedBox(height: 8),
                      _ChoiceGroup(
                        title: 'Condición',
                        options: meta.conditions,
                        labelOf: meta.label,
                        selected: _condition,
                        onSelected: (value) =>
                            setState(() => _condition = value),
                      ),
                      const SizedBox(height: 8),
                      _ChoiceGroup(
                        title: 'Tipo',
                        options: meta.types,
                        labelOf: (value) =>
                            meta.labels[value] ?? listingTypeLabel(value),
                        selected: _type,
                        onSelected: (value) => setState(() => _type = value),
                      ),
                      const SizedBox(height: 8),
                    ],
                    const UiText(
                      'Precio (S/)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _minPrice,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: localizedInputDecoration(
                              context,
                              labelText: 'Mínimo',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _maxPrice,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: localizedInputDecoration(
                              context,
                              labelText: 'Máximo',
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_priceError != null) ...[
                      const SizedBox(height: 8),
                      UiText(
                        _priceError!,
                        style: const TextStyle(color: upcxGranateDeep),
                      ),
                    ],
                    const SizedBox(height: 16),
                    _ChoiceGroup(
                      title: 'Ordenar por',
                      options: catalogSortOptions.keys.toList(),
                      labelOf: (value) => catalogSortOptions[value] ?? value,
                      includeAll: false,
                      selected: _sort,
                      onSelected: (value) => setState(() => _sort = value),
                    ),
                  ],
                ),
              ),
            ),
            // Always in reach, however long the list of filters gets.
            DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: upcxLine)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: upcxGutter,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: _clear,
                      child: const UiText('Limpiar'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _apply,
                        child: const UiText('Ver resultados'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChoiceGroup extends StatelessWidget {
  const _ChoiceGroup({
    required this.title,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.labelOf,
    this.includeAll = true,
  });

  final String title;
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;
  final String Function(String value)? labelOf;
  final bool includeAll;

  @override
  Widget build(BuildContext context) {
    final values = [if (includeAll) '', ...options];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UiText(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        // Each chip's touch area already sets it apart from the title and rows.
        Wrap(
          spacing: 8,
          children: [
            for (final value in values)
              ChoiceChip(
                label: UiText(
                  value.isEmpty ? 'Todos' : (labelOf?.call(value) ?? value),
                ),
                selected: selected == value,
                showCheckmark: false,
                onSelected: (_) => onSelected(value),
                selectedColor: upcxRose,
                side: BorderSide(
                  color: selected == value ? upcxGranate : upcxLine,
                ),
                labelStyle: TextStyle(
                  color: selected == value ? upcxGranate : upcxInk,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

String _amountText(double? value) {
  if (value == null) {
    return '';
  }
  return value % 1 == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(2);
}

double? _parseAmount(String text) {
  if (text.isEmpty) {
    return null;
  }
  return double.tryParse(text.replaceAll(',', '.'));
}
