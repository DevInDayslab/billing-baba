/// Rotating idle placeholders for the desktop top-bar global search field.
abstract final class GlobalSearchRotatingHints {
  static const rotationInterval = Duration(seconds: 4);

  static const hints = <String>[
    'Search party',
    'Search items',
    'Search invoices',
    'Search bills',
    'Search expenses',
    'Search payments',
  ];
}
