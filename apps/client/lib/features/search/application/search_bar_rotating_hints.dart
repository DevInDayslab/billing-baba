/// Rotating idle placeholders for the desktop sidebar search affordance.
///
/// Labels are display-only; tapping the field always opens the command search
/// dialog (same as Ctrl+F).
abstract final class SearchBarRotatingHints {
  static const rotationInterval = Duration(seconds: 4);

  /// Edit this list to add, remove, or reorder rotating placeholders.
  static const hints = <String>[
    'Open Anything',
    'Open Sale',
    'Open Purchase',
    'Open Party',
    'Open Items',
    'Open Reports',
  ];
}
