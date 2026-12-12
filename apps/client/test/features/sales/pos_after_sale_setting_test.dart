import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:billing_baba/features/sales/repositories/sale_invoice_settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('PosAfterSaleAction', () {
    test('new businesses see the bill preview after a sale', () {
      expect(
        SaleInvoiceSettings.defaults().posAfterSaleAction,
        PosAfterSaleAction.showPreview,
      );
    });

    test('unknown or missing stored values fall back to the preview', () {
      expect(
        PosAfterSaleAction.fromStorage(null),
        PosAfterSaleAction.showPreview,
      );
      expect(
        PosAfterSaleAction.fromStorage('nonsense'),
        PosAfterSaleAction.showPreview,
      );
    });

    test('every action round-trips through its storage name', () {
      for (final action in PosAfterSaleAction.values) {
        expect(PosAfterSaleAction.fromStorage(action.name), action);
      }
    });

    test('only the preview action opens the preview dialog', () {
      expect(PosAfterSaleAction.showPreview.showsPreview, isTrue);
      expect(PosAfterSaleAction.printAndContinue.showsPreview, isFalse);
      expect(PosAfterSaleAction.continueOnly.showsPreview, isFalse);
      expect(PosAfterSaleAction.printAndContinue.printsAutomatically, isTrue);
      expect(PosAfterSaleAction.showPreview.printsAutomatically, isFalse);
    });
  });

  test('the chosen action is saved and loaded back per business', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = SaleInvoiceSettingsRepository(
      StorageService(preferences: prefs),
      'business-1',
    );

    await repo.save(
      SaleInvoiceSettings.defaults().copyWith(
        posAfterSaleAction: PosAfterSaleAction.printAndContinue,
      ),
    );

    final loaded = await repo.load();
    expect(loaded.posAfterSaleAction, PosAfterSaleAction.printAndContinue);

    final other = SaleInvoiceSettingsRepository(
      StorageService(preferences: prefs),
      'business-2',
    );
    expect(
      (await other.load()).posAfterSaleAction,
      PosAfterSaleAction.showPreview,
    );
  });
}
