import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';

/// Batch/serial line attributes on sales document lines (sync + REST).
abstract final class SaleLineTrackingCodec {
  static Map<String, dynamic> toPayload(SaleLineItem item) {
    final serial = item.serialNo.trim();
    final batch = item.batchNo.trim();
    final model = item.modelNo.trim();
    final size = item.size.trim();
    final allocations = BatchAllocation.listToJson(item.batchAllocations);
    return {
      if (serial.isNotEmpty) 'serial_no': serial,
      if (batch.isNotEmpty) 'batch_no': batch,
      if (model.isNotEmpty) 'model_no': model,
      if (item.expDate != null) 'exp_date': _formatDate(item.expDate!),
      if (item.mfgDate != null) 'mfg_date': _formatDate(item.mfgDate!),
      if (size.isNotEmpty) 'size': size,
      if (allocations != null) 'batch_allocations': allocations,
    };
  }

  static SaleLineItem applyFromLineDto(
    SaleLineItem line,
    SalesDocumentLineDto dto,
  ) {
    return line.copyWith(
      serialNo: dto.serialNo ?? '',
      batchNo: dto.batchNo ?? '',
      modelNo: dto.modelNo ?? '',
      size: dto.size ?? '',
      expDate: _parseDate(dto.expDate),
      mfgDate: _parseDate(dto.mfgDate),
      freeQty: _parseAmount(dto.freeQuantity),
      packetCount: _parseAmount(dto.packetCount),
      batchAllocations: BatchAllocation.listFromJson(dto.batchAllocations),
    );
  }

  static double _parseAmount(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 0;
    return double.tryParse(raw) ?? 0;
  }

  static String? _optionalAmount(double value) {
    if (value <= 0) return null;
    return value.toStringAsFixed(4);
  }

  static String? freeQuantityStorage(SaleLineItem item) =>
      freeQuantityFromValues(item.freeQty);

  static String? packetCountStorage(SaleLineItem item) =>
      packetCountFromValues(item.packetCount);

  static String? freeQuantityFromValues(double value) => _optionalAmount(value);

  static String? packetCountFromValues(double value) {
    if (value <= 0) return null;
    return value.toStringAsFixed(0);
  }

  static ({
    String? serialNo,
    String? batchNo,
    String? modelNo,
    String? expDate,
    String? mfgDate,
    String? size,
    String? batchAllocations,
  })
  localStorageFields(SaleLineItem item) {
    final payload = toPayload(item);
    return (
      serialNo: payload['serial_no'] as String?,
      batchNo: payload['batch_no'] as String?,
      modelNo: payload['model_no'] as String?,
      expDate: payload['exp_date'] as String?,
      mfgDate: payload['mfg_date'] as String?,
      size: payload['size'] as String?,
      batchAllocations: payload['batch_allocations'] as String?,
    );
  }

  static String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? _parseDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }
}
