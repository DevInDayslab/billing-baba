import 'package:billing_baba/features/inventory/application/available_batches_provider.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/inventory/presentation/shared/batch_picker_field.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Batch cell for a sale line when expiry tracking is on: picks from the
/// batches that still have stock. Falls back to [fallback] (the free-text
/// field) while an item has no tracked batches.
class SaleBatchCell extends ConsumerWidget {
  const SaleBatchCell({
    required this.item,
    required this.onChanged,
    required this.fallback,
    super.key,
  });

  final SaleLineItem item;
  final ValueChanged<SaleLineItem> onChanged;
  final Widget fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemId = item.itemId;
    if (itemId == null) return fallback;
    final batches = ref.watch(availableBatchesProvider(itemId)).value;
    if (batches == null || batches.isEmpty) return fallback;
    return BatchPickerField(
      batches: batches,
      batchNo: item.batchNo,
      expDate: item.expDate,
      onPicked: (StockBatch? picked) => onChanged(
        picked == null
            ? item.copyWith(batchNo: '', clearExpDate: true, clearMfgDate: true)
            : item.copyWith(
                batchNo: picked.identity.batchNo,
                expDate: picked.identity.expDate,
                mfgDate: picked.identity.mfgDate,
                clearExpDate: picked.identity.expDate == null,
                clearMfgDate: picked.identity.mfgDate == null,
              ),
      ),
    );
  }
}
