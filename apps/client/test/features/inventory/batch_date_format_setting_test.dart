import 'package:billing_baba/features/inventory/models/item_vyapar_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the only batch date formats are dd/mm/yyyy (default) and mm/yyyy', () {
    expect(
      ItemFieldCatalog.batchDateFormatOptions.map((o) => o.id),
      ['dd/mm/yyyy', 'mm/yyyy'],
    );
    expect(ItemFieldCatalog.defaultBatchDateFormatId, 'dd/mm/yyyy');
    expect(ItemVyaparExtension.defaults().batchExpDateFormatId, 'dd/mm/yyyy');
  });

  test('legacy saved formats keep their meaning', () {
    expect(ItemFieldCatalog.resolveBatchDateFormatId('mm/yy'), 'mm/yyyy');
    expect(ItemFieldCatalog.resolveBatchDateFormatId('dd/mm/yy'), 'dd/mm/yyyy');
    expect(ItemFieldCatalog.resolveBatchDateFormatId(null), 'dd/mm/yyyy');
    final restored = ItemVyaparExtension.fromJson({
      'batchExpDateFormatId': 'mm/yy',
    });
    expect(restored.batchExpDateFormatId, 'mm/yyyy');
  });

  test('patterns and month-year flag', () {
    expect(ItemFieldCatalog.intlPatternForDateFormatId('mm/yyyy'), 'MM/yyyy');
    expect(ItemFieldCatalog.intlPatternForDateFormatId(null), 'dd/MM/yyyy');
    expect(ItemFieldCatalog.batchDateFormatIsMonthYear('mm/yyyy'), isTrue);
    expect(ItemFieldCatalog.batchDateFormatIsMonthYear('dd/mm/yyyy'), isFalse);
  });
}
