import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/sales/application/sale_transaction_features.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_table_columns.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final saleInvoiceTableColumnVisibilityProvider =
    NotifierProvider<
      SaleInvoiceTableColumnVisibilityNotifier,
      SaleInvoiceTableColumnVisibility
    >(SaleInvoiceTableColumnVisibilityNotifier.new);

class SaleInvoiceTableColumnVisibilityNotifier
    extends Notifier<SaleInvoiceTableColumnVisibility> {
  @override
  SaleInvoiceTableColumnVisibility build() {
    ref.listen(currentBusinessProvider, (_, _) {
      ref.invalidateSelf();
    });
    _loadPreference();
    return SaleInvoiceTableColumnVisibility.defaults;
  }

  String? get _storageKey {
    final businessId = ref.read(currentBusinessProvider)?.id;
    if (businessId == null || businessId.isEmpty) return null;
    return '${StorageKeys.saleInvoiceTableColumnVisibility}_$businessId';
  }

  Future<void> _loadPreference() async {
    final key = _storageKey;
    if (key == null) return;

    final storage = await ref.read(storageServiceProvider.future);
    final decoded = SaleInvoiceTableColumnVisibility.decode(storage.read(key));
    if (decoded != state) {
      state = decoded;
    }
  }

  Future<void> _persist(SaleInvoiceTableColumnVisibility visibility) async {
    final key = _storageKey;
    if (key == null) return;

    final storage = await ref.read(storageServiceProvider.future);
    await storage.write(key, visibility.encode());
  }

  void toggleColumn(SaleInvoiceTableColumn column) {
    final next = state.toggle(column);
    state = next;
    _persist(next);
  }
}

/// Whether a column should render for the current user prefs + sale settings.
bool saleInvoiceTableColumnShown(
  SaleInvoiceTableColumn column,
  SaleInvoiceTableColumnVisibility visibility,
  SaleInvoiceTableColumnFlags featureFlags,
) => visibility.isShown(column, featureFlags: featureFlags);
