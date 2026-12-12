/// Stored vs display labels for Vyapar-style item field settings.
///
/// Empty storage means "use the default hint label" (shown as placeholder in UI).
abstract final class ItemVyaparLabelCodec {
  static String resolve(String stored, String defaultLabel) {
    final trimmed = stored.trim();
    if (trimmed.isEmpty) return defaultLabel;
    return trimmed;
  }

  /// Text shown in settings editors (empty when still on the default label).
  static String editorText(String stored, String defaultLabel) {
    final trimmed = stored.trim();
    if (trimmed.isEmpty || trimmed == defaultLabel) return '';
    return trimmed;
  }

  /// Text for a field editor: like [editorText], but an enabled field that
  /// is still on its default shows [defaultLabel] pre-filled (and editable).
  /// Disabled fields leave the box empty so only the hint shows.
  static String fieldEditorText(
    String stored,
    String defaultLabel, {
    required bool enabled,
  }) {
    final text = editorText(stored, defaultLabel);
    if (text.isEmpty && enabled) return defaultLabel;
    return text;
  }

  static String normalizeOnSave(String typed, String defaultLabel) {
    final trimmed = typed.trim();
    if (trimmed.isEmpty || trimmed == defaultLabel) return '';
    return trimmed;
  }

  static String fromJsonValue(Object? raw, String defaultLabel) {
    if (raw == null) return '';
    return normalizeOnSave(raw.toString(), defaultLabel);
  }
}

abstract final class ItemVyaparDefaultLabels {
  static const mrp = 'MRP';
  static const serial = 'Serial No.';
  static const batchNo = 'Batch No.';
  static const expDate = 'Exp. Date';
  static const mfgDate = 'Mfg. Date';
  static const modelNo = 'Model No.';
  static const size = 'Size';
}
