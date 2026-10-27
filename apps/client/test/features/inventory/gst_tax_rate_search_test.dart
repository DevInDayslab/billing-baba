import 'package:billing_baba/features/inventory/utils/gst_tax_rate_catalog.dart';
import 'package:collection/collection.dart';
import 'package:billing_baba/features/inventory/utils/gst_tax_rate_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final options = GstTaxRateCatalog.allOptions();

  GstTaxRateOption? findTitle(String title) {
    return options.where((o) => o.title == title).firstOrNull;
  }

  group('GstTaxRateSearch', () {
    test('matches tokens in any order', () {
      final igst18 = findTitle('IGST @ 18%');
      expect(igst18, isNotNull);
      expect(GstTaxRateSearch.score(igst18!, '18 igst'), isNotNull);
      expect(GstTaxRateSearch.score(igst18!, 'igst 18'), isNotNull);
    });

    test('gst token does not match igst-only labels', () {
      final igst18 = findTitle('IGST @ 18%');
      final gst18 = findTitle('GST @ 18%');
      expect(igst18, isNotNull);
      expect(gst18, isNotNull);

      final ranked = GstTaxRateSearch.filterAndRank(options, 'gst 18');
      expect(ranked.any((o) => o.title == 'GST @ 18%'), isTrue);
      expect(ranked.any((o) => o.title == 'IGST @ 18%'), isFalse);
    });

    test('ranks closer label matches higher', () {
      final ranked = GstTaxRateSearch.filterAndRank(options, '18');
      expect(ranked.isNotEmpty, isTrue);
      expect(
        ranked
            .take(4)
            .any((o) => o.title.contains('18%') || o.percent == 18),
        isTrue,
      );
    });

    test('nil and exempt keywords match zero slab', () {
      final nil = findTitle('Nil / Exempt (0%)');
      expect(nil, isNotNull);
      expect(GstTaxRateSearch.score(nil!, 'exempt'), isNotNull);
      expect(GstTaxRateSearch.score(nil!, 'nil'), isNotNull);
    });
  });
}
