/// Rack capacity is stored in the item location `shelf` column as digits only.
abstract final class RackLocationCapacity {
  static int? fromShelf(String? shelf) {
    final trimmed = shelf?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (!RegExp(r'^\d+$').hasMatch(trimmed)) return null;
    return int.tryParse(trimmed);
  }

  static String? toShelf(int capacity) {
    if (capacity <= 0) return null;
    return capacity.toString();
  }
}
