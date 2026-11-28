/// Rotating idle placeholders for the sale-return source pane search field.
abstract final class ReturnSourceSearchRotatingHints {
  static const rotationInterval = Duration(seconds: 4);

  static const hints = <String>[
    'Search invoice number',
    'Search items',
    'Search by amount',
    'Search SKU or barcode',
  ];
}
