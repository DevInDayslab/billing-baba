import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/settings/application/settings_save_feedback.dart';
import 'package:billing_baba/features/settings/application/settings_save_messages.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:billing_baba/features/sales/repositories/sale_invoice_settings_repository.dart';
import 'package:billing_baba/features/settings/application/business_client_preferences_sync_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'sale_invoice_settings_provider.g.dart';

/// Sale invoice number field visible on transaction forms.
final saleInvoiceBillNumberVisibleProvider = Provider<bool>((ref) {
  final settings = ref.watch(saleInvoiceSettingsProvider).asData?.value;
  return settings?.invoiceBillNumberEnabled ?? true;
});

/// User may type the sale invoice number (Settings → Transaction).
final saleManualInvoiceNumberEnabledProvider = Provider<bool>((ref) {
  final settings = ref.watch(saleInvoiceSettingsProvider).asData?.value;
  if (settings == null) return false;
  return settings.invoiceBillNumberEnabled &&
      settings.manualInvoiceNumberEnabled;
});

/// User may change transaction date and time on forms (Settings → Transaction).
final saleEditTransactionDateAndTimeEnabledProvider = Provider<bool>((ref) {
  final settings = ref.watch(saleInvoiceSettingsProvider).asData?.value;
  return settings?.editTransactionDateAndTimeEnabled ?? false;
});

/// Desktop: new sale documents open on the unified counter when enabled.
final saleTransactionCreateUiProvider = Provider<SaleTransactionCreateUi>((
  ref,
) {
  final settings = ref.watch(saleInvoiceSettingsProvider).asData?.value;
  return settings?.transactionCreateUi ?? SaleTransactionCreateUi.classicForm;
});

/// Desktop POS / sale screen window presentation.
final saleScreenWindowModeProvider = Provider<SaleScreenWindowMode>((ref) {
  final settings = ref.watch(saleInvoiceSettingsProvider).asData?.value;
  return settings?.saleScreenWindowMode ?? SaleScreenWindowMode.workArea;
});

/// What the desktop POS does after a sale is completed.
final posAfterSaleActionProvider = Provider<PosAfterSaleAction>((ref) {
  final settings = ref.watch(saleInvoiceSettingsProvider).asData?.value;
  return settings?.posAfterSaleAction ?? PosAfterSaleAction.showPreview;
});

typedef SaleInvoiceSettingsUpdater =
    SaleInvoiceSettings Function(
      SaleInvoiceSettings settings,
    );

@Riverpod(keepAlive: true)
Future<SaleInvoiceSettingsRepository> saleInvoiceSettingsRepository(
  Ref ref,
) async {
  final storage = await ref.watch(storageServiceProvider.future);
  final businessId = ref.watch(currentBusinessProvider)?.id ?? '';
  final cloudSync = await ref.watch(
    businessClientPreferencesSyncProvider.future,
  );
  return SaleInvoiceSettingsRepository(
    storage,
    businessId,
    cloudSync: cloudSync,
  );
}

@Riverpod(keepAlive: true)
class SaleInvoiceSettingsNotifier extends _$SaleInvoiceSettingsNotifier {
  @override
  Future<SaleInvoiceSettings> build() async {
    final firmId = ref.watch(currentBusinessProvider)?.id;
    ref.listen(currentBusinessProvider, (_, _) {
      ref.invalidateSelf();
    });
    final repository = await ref.watch(
      saleInvoiceSettingsRepositoryProvider.future,
    );
    return repository.load(firmId: firmId);
  }

  Future<void> updateSettings(
    SaleInvoiceSettingsUpdater updater, {
    bool silent = true,
  }) async {
    final current = state;
    if (!current.hasValue) return;

    final next = updater(current.requireValue);
    state = AsyncData(next);

    final repository = await ref.read(
      saleInvoiceSettingsRepositoryProvider.future,
    );
    await repository.save(next);
    if (!silent) {
      notifySettingsSaved(message: SettingsSaveMessages.transaction);
    }
  }
}
