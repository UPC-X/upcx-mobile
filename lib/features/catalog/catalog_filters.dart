const catalogSortOptions = <String, String>{
  'recent': 'Más recientes',
  'price_asc': 'Precio: menor a mayor',
  'price_desc': 'Precio: mayor a menor',
};

/// Filters sent to GET /listings. Empty strings mean "any".
class CatalogFilters {
  const CatalogFilters({
    this.query = '',
    this.campus = '',
    this.category = '',
    this.condition = '',
    this.type = '',
    this.minPrice,
    this.maxPrice,
    this.sort = 'recent',
  });

  final String query;
  final String campus;
  final String category;
  final String condition;
  final String type;
  final double? minPrice;
  final double? maxPrice;
  final String sort;

  bool get hasPrice => minPrice != null || maxPrice != null;

  /// Narrowing choices, shown as the badge on the filter button.
  int get activeCount =>
      [
        campus,
        category,
        condition,
        type,
      ].where((value) => value.isNotEmpty).length +
      (hasPrice ? 1 : 0);

  bool get isDefault => query.isEmpty && activeCount == 0 && sort == 'recent';

  CatalogFilters withQuery(String text) => CatalogFilters(
    query: text,
    campus: campus,
    category: category,
    condition: condition,
    type: type,
    minPrice: minPrice,
    maxPrice: maxPrice,
    sort: sort,
  );

  Map<String, String> toQuery({required int limit, required int offset}) => {
    if (query.isNotEmpty) 'q': query,
    if (campus.isNotEmpty) 'campus': campus,
    if (category.isNotEmpty) 'category': category,
    if (condition.isNotEmpty) 'condition': condition,
    if (type.isNotEmpty) 'type': type,
    if (minPrice != null) 'min_price': '$minPrice',
    if (maxPrice != null) 'max_price': '$maxPrice',
    'sort': sort,
    'limit': '$limit',
    'offset': '$offset',
  };
}
