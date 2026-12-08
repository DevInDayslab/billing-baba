import 'dart:convert';

import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/opening_stock_batch_row.dart';

/// Per-item inventory tracking mode and opening batch rows in `items.custom_fields`.
abstract final class ItemInventoryTrackingCodec {
  static const trackingModeKey = '_bb_inventory_tracking_mode';
  static const openingBatchesKey = '_bb_opening_stock_batches';

  /// Opening serial numbers for a serial-only item. When the item is batch
  /// tracked too, serials live on each opening batch row instead.
  static const openingSerialsKey = '_bb_opening_serials';

  static const modeBatch = 'batch';
  static const modeSerial = 'serial';

  /// The mode value holds every active mode, comma separated (`batch`,
  /// `serial` or `batch,serial`). Older single-value rows read unchanged.
  static void applyFormState(
    Map<String, String> target,
    AddItemFormState form,
  ) {
    final modes = <String>[
      if (form.batchTrackingEnabled) modeBatch,
      if (form.serialTrackingEnabled) modeSerial,
    ];
    if (modes.isEmpty) {
      target.remove(trackingModeKey);
      target.remove(openingBatchesKey);
      target.remove(openingSerialsKey);
      return;
    }
    target[trackingModeKey] = modes.join(',');

    if (form.batchTrackingEnabled && form.openingStockBatches.isNotEmpty) {
      target[openingBatchesKey] = jsonEncode(
        form.openingStockBatches
            .map(
              (r) =>
                  _encodeBatchRow(r, withSerials: form.serialTrackingEnabled),
            )
            .toList(),
      );
    } else {
      target.remove(openingBatchesKey);
    }

    final serials = _cleanSerials(form.openingSerialNos);
    if (form.serialTrackingEnabled &&
        !form.batchTrackingEnabled &&
        serials.isNotEmpty) {
      target[openingSerialsKey] = jsonEncode(serials);
    } else {
      target.remove(openingSerialsKey);
    }
  }

  static bool batchModeFrom(Object? customFields) =>
      _modesFrom(customFields).contains(modeBatch);

  static bool serialModeFrom(Object? customFields) =>
      _modesFrom(customFields).contains(modeSerial);

  static List<String> openingSerialsFrom(Object? customFields) {
    final raw = _asStringMap(customFields)?[openingSerialsKey]?.toString();
    return _decodeSerials(raw);
  }

  static List<OpeningStockBatchRow> openingBatchesFrom(Object? customFields) {
    final map = _asStringMap(customFields);
    if (map == null) return const [];
    final raw = map[openingBatchesKey]?.toString();
    if (raw == null || raw.trim().isEmpty) return const [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final rows = <OpeningStockBatchRow>[];
      for (var i = 0; i < decoded.length; i++) {
        final entry = decoded[i];
        if (entry is! Map) continue;
        final m = entry.map((k, v) => MapEntry(k.toString(), v));
        rows.add(
          OpeningStockBatchRow(
            id: (m['id'] as String?)?.trim().isNotEmpty == true
                ? m['id'] as String
                : 'batch_$i',
            batchNo: m['batch_no']?.toString() ?? '',
            modelNo: m['model_no']?.toString() ?? '',
            size: m['size']?.toString() ?? '',
            mfgDate: _parseOptionalDate(m['mfg_date']?.toString()),
            expDate: _parseOptionalDate(m['exp_date']?.toString()),
            openingQty:
                double.tryParse(m['opening_qty']?.toString() ?? '') ?? 0,
            mrp: double.tryParse(m['mrp']?.toString() ?? '') ?? 0,
            serialNos: _serialsFromJson(m['serial_nos']),
          ),
        );
      }
      return rows;
    } on Object {
      return const [];
    }
  }

  static Set<String> _modesFrom(Object? customFields) {
    final map = _asStringMap(customFields);
    final raw = map?[trackingModeKey]?.toString().trim().toLowerCase();
    if (raw == null || raw.isEmpty) return const {};
    return raw
        .split(',')
        .map((m) => m.trim())
        .where((m) => m == modeBatch || m == modeSerial)
        .toSet();
  }

  static Map<String, dynamic> _encodeBatchRow(
    OpeningStockBatchRow row, {
    required bool withSerials,
  }) {
    final serials = withSerials
        ? _cleanSerials(row.serialNos)
        : const <String>[];
    return {
      'id': row.id,
      if (row.batchNo.isNotEmpty) 'batch_no': row.batchNo,
      if (row.modelNo.isNotEmpty) 'model_no': row.modelNo,
      if (row.size.isNotEmpty) 'size': row.size,
      if (row.mfgDate != null) 'mfg_date': _formatDate(row.mfgDate!),
      if (row.expDate != null) 'exp_date': _formatDate(row.expDate!),
      if (row.openingQty > 0) 'opening_qty': row.openingQty.toString(),
      if (row.mrp > 0) 'mrp': row.mrp.toString(),
      if (serials.isNotEmpty) 'serial_nos': serials,
    };
  }

  /// Trims, drops blanks and case-insensitive duplicates, keeps entry order.
  static List<String> _cleanSerials(Iterable<String> serials) {
    final seen = <String>{};
    final out = <String>[];
    for (final s in serials) {
      final t = s.trim();
      if (t.isEmpty || !seen.add(t.toLowerCase())) continue;
      out.add(t);
    }
    return out;
  }

  static List<String> _serialsFromJson(Object? raw) {
    if (raw is List) return _cleanSerials(raw.map((e) => e.toString()));
    return const [];
  }

  static List<String> _decodeSerials(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      return _serialsFromJson(jsonDecode(raw));
    } on Object {
      return const [];
    }
  }

  static String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? _parseOptionalDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }

  static Map<String, dynamic>? _asStringMap(Object? raw) {
    if (raw == null) return null;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((key, value) => MapEntry(key.toString(), value));
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) {
          return decoded.map((key, value) => MapEntry(key.toString(), value));
        }
      } on Object {
        return null;
      }
    }
    return null;
  }
}
