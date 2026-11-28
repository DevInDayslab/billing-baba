/// Encodes persisted column widths keyed by stable column ids.
abstract final class ResizableTableColumnLayoutCodec {
  static String encode(Map<String, double> widths) {
    if (widths.isEmpty) return '';
    final entries = widths.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return entries
        .map((e) => '${e.key}=${e.value.toStringAsFixed(1)}')
        .join(';');
  }

  static Map<String, double> decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return {};

    final parsed = <String, double>{};
    for (final part in raw.split(';')) {
      final segment = part.trim();
      if (segment.isEmpty) continue;
      final eq = segment.indexOf('=');
      if (eq <= 0) continue;
      final key = segment.substring(0, eq).trim();
      final value = double.tryParse(segment.substring(eq + 1).trim());
      if (key.isEmpty || value == null || value <= 0) continue;
      parsed[key] = value;
    }
    return parsed;
  }
}
