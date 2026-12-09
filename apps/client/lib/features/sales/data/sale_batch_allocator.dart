import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/inventory/data/stock_batch_local_data_source.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';

/// Records which stock batches a finalized sale or sales return touches.
///
/// Writes `batch_allocations` onto the local lines and reports the lines that
/// changed so the caller can sync them. Does nothing while expiry tracking is
/// off, and never blocks a sale when batches are short.
class SaleBatchAllocator {
  SaleBatchAllocator({
    required StockBatchLocalDataSource batches,
    required SalesLocalDataSource sales,
    required GodownLocalSource godowns,
    required Future<bool> Function() enabled,
  }) : _batches = batches,
       _sales = sales,
       _godowns = godowns,
       _enabled = enabled;

  final StockBatchLocalDataSource _batches;
  final SalesLocalDataSource _sales;
  final GodownLocalSource _godowns;
  final Future<bool> Function() _enabled;

  /// Godown the document's stock moves in (same rule as the stock applier).
  Future<String> resolveGodown({
    required String businessId,
    required String documentId,
    String? godownId,
  }) async {
    bool usable(String? id) => id != null && id.isNotEmpty && id != 'default';
    if (usable(godownId)) return godownId!;
    final stored = await _sales.getDocumentGodownId(documentId);
    if (usable(stored)) return stored!;
    return await _godowns.getDefaultGodownId(businessId) ?? '';
  }

  /// Returns `lineId → new allocation json` for every line whose value changed.
  Future<Map<String, String?>> allocate({
    required String businessId,
    required SalesDocumentDto document,
    String? godownId,
  }) async {
    if (!await _enabled()) return const {};
    final type = document.documentType;
    final isReturn = type == 'sales_return';
    if (!isReturn &&
        !StockBatchLocalDataSource.outboundSaleTypes.contains(type)) {
      return const {};
    }

    final godown = await resolveGodown(
      businessId: businessId,
      documentId: document.id,
      godownId: godownId,
    );
    final lines = [...document.lines]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final planLines = [
      for (final line in lines)
        AllocationLine(
          lineId: line.id,
          itemId: line.itemId,
          qty: double.tryParse(line.quantity) ?? 0,
          batchNo: line.batchNo ?? '',
          expDate: DateTime.tryParse(line.expDate ?? ''),
        ),
    ];

    final Map<String, List<BatchAllocation>> plan;
    if (isReturn) {
      plan = planReturnAllocations(
        lines: planLines,
        sourceByItem: await _sourceAllocations(document.convertedFromId),
      );
    } else {
      plan = planSaleAllocations(
        lines: planLines,
        available: await _batches.loadBatches(
          businessId: businessId,
          godownId: godown,
          excludeSalesDocumentId: document.id,
        ),
        godownId: godown,
      );
    }

    final now = DateTime.now().toUtc();
    final changed = <String, String?>{};
    for (final line in lines) {
      final next = BatchAllocation.listToJson(plan[line.id] ?? const []);
      if (next == line.batchAllocations) continue;
      await _sales.setLineBatchAllocations(
        lineId: line.id,
        allocationsJson: next,
        updatedAt: now,
      );
      changed[line.id] = next;
    }
    return changed;
  }

  Future<Map<String, List<BatchAllocation>>> _sourceAllocations(
    String? sourceDocumentId,
  ) async {
    if (sourceDocumentId == null || sourceDocumentId.isEmpty) return const {};
    final source = await _sales.getDocument(sourceDocumentId);
    if (source == null) return const {};
    final out = <String, List<BatchAllocation>>{};
    for (final line in source.lines) {
      out
          .putIfAbsent(line.itemId, () => [])
          .addAll(BatchAllocation.listFromJson(line.batchAllocations));
    }
    return out;
  }
}
