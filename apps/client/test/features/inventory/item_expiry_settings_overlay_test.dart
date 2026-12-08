import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/utils/item_add_item_visibility.dart';
import 'package:billing_baba/features/inventory/utils/item_batch_tracking_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'expiry tracking on exposes batch tracking with batch no and expiry',
    () {
      final base = ItemSettings.defaults();
      expect(base.addItemVisibility.showBatchTrackingSelector, isFalse);

      final on = base.withExpiryTracking(enabled: true);
      expect(on.addItemVisibility.showBatchTrackingSelector, isTrue);
      final fields = on.vyapar.openingStockBatchColumns().map((c) => c.field);
      expect(fields, contains(ItemBatchTrackingField.batchNo));
      expect(fields, contains(ItemBatchTrackingField.expDate));
    },
  );

  test('expiry tracking off leaves the settings untouched', () {
    final base = ItemSettings.defaults();
    expect(identical(base.withExpiryTracking(enabled: false), base), isTrue);
  });

  test('expiry tracking works alongside serial tracking', () {
    final serial = ItemSettings.defaults().copyWithVyapar(
      (v) => v.copyWith(serialTrackingEnabled: true),
    );
    final on = serial.withExpiryTracking(enabled: true);
    expect(on.vyapar.serialTrackingEnabled, isTrue);
    expect(on.vyapar.batchExpDateEnabled, isTrue);
    expect(on.addItemVisibility.showBatchTrackingSelector, isTrue);
    expect(on.addItemVisibility.showSerialTrackingSelector, isTrue);
  });
}
