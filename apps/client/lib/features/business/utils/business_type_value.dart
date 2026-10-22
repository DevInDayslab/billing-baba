/// Canonical separator for multiple business types in `business_type` storage.
const String kBusinessTypeStorageSeparator = ', ';

/// Parses a stored business type string into individual selections.
List<String> parseBusinessTypes(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  return raw
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
}

/// Serializes business type selections for API / local storage.
String formatBusinessTypes(List<String> types) {
  if (types.isEmpty) return '';
  return types.join(kBusinessTypeStorageSeparator);
}

/// Dropdown options including any stored values outside the canonical list.
List<String> businessTypeDropdownItems(
  List<String> canonical,
  List<String> selected,
) {
  final extras = selected.where((value) => !canonical.contains(value));
  return [...extras, ...canonical];
}
