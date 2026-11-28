import 'dart:convert';

import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/opening_stock_batch_row.dart';

/// Per-item inventory tracking mode and opening batch rows in `items.custom_fields`.
abstract final class ItemInventoryTrackingCodec {
  static const trackingModeKey = '_bb_inventory_tracking_mode';
  static const openingBatchesKey = '_bb_opening_stock_batches';

  static const modeBatch = 'batch';
  static const modeSerial = 'serial';

  static void applyFormState(
    Map<String, String> target,
    AddItemFormState form,
  ) {
    if (form.batchTrackingEnabled) {
      target[trackingModeKey] = modeBatch;
      if (form.openingStockBatches.isNotEmpty) {
        target[openingBatchesKey] = jsonEncode(
          form.openingStockBatches.map(_encodeBatchRow).toList(),
        );
      } else {
        target.remove(openingBatchesKey);
      }
      return;
    }
    if (form.serialTrackingEnabled) {
      target[trackingModeKey] = modeSerial;
      target.remove(openingBatchesKey);
      return;
    }
    target.remove(trackingModeKey);
    target.remove(openingBatchesKey);
  }

  static bool batchModeFrom(Object? customFields) =>
      _modeFrom(customFields) == modeBatch;

  static bool serialModeFrom(Object? customFields) =>
      _modeFrom(customFields) == modeSerial;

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
          ),
        );
      }
      return rows;
    } on Object {
      return const [];
    }
  }

  static String? _modeFrom(Object? customFields) {
    final map = _asStringMap(customFields);
    final raw = map?[trackingModeKey]?.toString().trim().toLowerCase();
    if (raw == modeBatch || raw == modeSerial) return raw;
    return null;
  }

  static Map<String, dynamic> _encodeBatchRow(OpeningStockBatchRow row) => {
    'id': row.id,
    if (row.batchNo.isNotEmpty) 'batch_no': row.batchNo,
    if (row.modelNo.isNotEmpty) 'model_no': row.modelNo,
    if (row.size.isNotEmpty) 'size': row.size,
    if (row.mfgDate != null) 'mfg_date': _formatDate(row.mfgDate!),
    if (row.expDate != null) 'exp_date': _formatDate(row.expDate!),
    if (row.openingQty > 0) 'opening_qty': row.openingQty.toString(),
    if (row.mrp > 0) 'mrp': row.mrp.toString(),
  };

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
