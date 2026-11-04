import 'package:billing_baba/features/gst_reference/data/hsn_sac_catalog_loader.dart';
import 'package:billing_baba/features/gst_reference/models/hsn_sac_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HsnSacCatalogLoader', () {
    const sample = [
      HsnSacEntry(code: '01', description: 'LIVE ANIMALS', isService: false),
      HsnSacEntry(code: '0101', description: 'LIVE HORSES', isService: false),
      HsnSacEntry(
        code: '995411',
        description: 'Construction services',
        isService: true,
      ),
    ];

    test('filterByScope limits goods vs services', () {
      final goods = HsnSacCatalogLoader.filterByScope(
        sample,
        HsnSacPickerScope.goods,
      );
      expect(goods, hasLength(2));
      expect(goods.every((e) => e.isGoods), isTrue);

      final services = HsnSacCatalogLoader.filterByScope(
        sample,
        HsnSacPickerScope.services,
      );
      expect(services, hasLength(1));
      expect(services.first.code, '995411');
    });

    test('search matches code and description tokens', () {
      final results = HsnSacCatalogLoader.search(sample, 'live horse');
      expect(results, hasLength(1));
      expect(results.first.code, '0101');

      final byCode = HsnSacCatalogLoader.search(sample, '9954');
      expect(byCode, hasLength(1));
      expect(byCode.first.isService, isTrue);
    });
  });
}
