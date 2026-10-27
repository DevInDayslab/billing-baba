import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/shared/utils/resizable_table_column_layout_codec.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Stable ids for transaction list tables (per business).
abstract final class TransactionTableLayoutIds {
  static const saleInvoices = 'sale_invoices';
}

final transactionTableColumnWidthsProvider =
    NotifierProvider<
      TransactionTableColumnWidthsNotifier,
      Map<String, Map<String, double>>
    >(TransactionTableColumnWidthsNotifier.new);

class TransactionTableColumnWidthsNotifier
    extends Notifier<Map<String, Map<String, double>>> {
  final Set<String> _loadedTableIds = {};

  @override
  Map<String, Map<String, double>> build() {
    ref.listen(currentBusinessProvider, (_, _) {
      _loadedTableIds.clear();
      ref.invalidateSelf();
    });
    return {};
  }

  String? _storageKey(String tableId) {
    final businessId = ref.read(currentBusinessProvider)?.id;
    if (businessId == null || businessId.isEmpty) return null;
    return '${StorageKeys.transactionTableColumnWidths}_${tableId}_$businessId';
  }

  Map<String, double> widthsFor(String tableId) => state[tableId] ?? const {};

  Future<void> ensureLoaded(String tableId) async {
    if (_loadedTableIds.contains(tableId)) return;

    final key = _storageKey(tableId);
    if (key == null) return;

    final storage = await ref.read(storageServiceProvider.future);
    final decoded = ResizableTableColumnLayoutCodec.decode(storage.read(key));
    _loadedTableIds.add(tableId);
    if (decoded.isEmpty) return;

    state = {...state, tableId: decoded};
  }

  Future<void> mergeWidths(
    String tableId,
    Map<String, double> partial,
  ) async {
    if (partial.isEmpty) return;

    final merged = {...widthsFor(tableId), ...partial};
    state = {...state, tableId: merged};
    _loadedTableIds.add(tableId);

    final key = _storageKey(tableId);
    if (key == null) return;

    final storage = await ref.read(storageServiceProvider.future);
    await storage.write(key, ResizableTableColumnLayoutCodec.encode(merged));
  }
}
