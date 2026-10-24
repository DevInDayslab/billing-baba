import 'dart:convert';

import 'package:billing_baba/features/inventory/models/item_vyapar_settings.dart';

/// Per-item custom field values keyed by slot index (0..5).
abstract final class ItemCustomFieldsCodec {
  static const int slotCount = ItemFieldCatalog.customFieldCount;

  static List<String> emptyValues() => List.filled(slotCount, '');

  static Map<String, String> encode(List<String> values) {
    final map = <String, String>{};
    for (var i = 0; i < slotCount; i++) {
      final v = i < values.length ? values[i].trim() : '';
      if (v.isNotEmpty) map['$i'] = v;
    }
    return map;
  }

  static List<String> decode(Object? raw) {
    final result = emptyValues();
    if (raw == null) return result;

    Map<String, dynamic>? map;
    if (raw is Map<String, dynamic>) {
      map = raw;
    } else if (raw is Map) {
      map = raw.map((key, value) => MapEntry(key.toString(), value));
    } else if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          map = decoded;
        } else if (decoded is Map) {
          map = decoded.map((key, value) => MapEntry(key.toString(), value));
        }
      } on Object {
        return result;
      }
    }
    if (map == null) return result;

    for (var i = 0; i < slotCount; i++) {
      final key = '$i';
      final value = map[key];
      if (value is String && value.trim().isNotEmpty) {
        result[i] = value.trim();
      } else if (value != null) {
        result[i] = value.toString().trim();
      }
    }
    return result;
  }
}
