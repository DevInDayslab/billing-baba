import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Item Settings → Party wise item rate.
final partyWiseItemRateEnabledProvider = Provider<bool>((ref) {
  final settings = ref.watch(itemSettingsProvider).value;
  return settings?.partyWiseItemRate ??
      ItemSettings.defaults().partyWiseItemRate;
});

/// A remembered party rate plus the tax mode it was billed under, so the rate
/// is not re-read as tax-inclusive/exclusive against the item's default.
class PartyWiseRate {
  const PartyWiseRate(this.price, {required this.taxInclusive});
  final double price;
  final bool taxInclusive;
}

/// Last finalized sale unit price for [partyId] + [itemId], or null if unknown.
Future<PartyWiseRate?> readPartyWiseLastSaleUnitPrice(
  Ref ref, {
  required String? partyId,
  required String itemId,
}) async {
  if (!ref.read(partyWiseItemRateEnabledProvider)) return null;
  final trimmedParty = partyId?.trim() ?? '';
  final trimmedItem = itemId.trim();
  if (trimmedParty.isEmpty || trimmedItem.isEmpty) return null;

  final businessId = ref.read(currentBusinessProvider)?.id;
  if (businessId == null || businessId.isEmpty) return null;

  final db = ref.read(appDatabaseProvider);
  final saleTypes = SalesConstants.saleUnitPriceHistoryDocumentTypes
      .map((t) => "'$t'")
      .join(', ');
  final rows = await db
      .customSelect(
        '''
SELECT l.unit_price AS price, l.price_is_tax_inclusive AS inclusive
FROM sales_document_lines_local AS l
INNER JOIN sales_documents_local AS d ON d.id = l.sales_document_id
WHERE l.business_id = ?1
  AND l.item_id = ?2
  AND d.party_id = ?3
  AND l.is_deleted = 0
  AND d.is_deleted = 0
  AND d.status = 'finalized'
  AND d.document_type IN ($saleTypes)
ORDER BY d.document_date DESC, l.created_at DESC
LIMIT 1
''',
        variables: [
          Variable<String>(businessId),
          Variable<String>(trimmedItem),
          Variable<String>(trimmedParty),
        ],
        readsFrom: {
          db.salesDocumentLinesLocal,
          db.salesDocumentsLocal,
        },
      )
      .get();

  if (rows.isEmpty) return null;
  final price = double.tryParse(rows.first.read<String>('price')) ?? 0;
  if (price <= 0) return null;
  return PartyWiseRate(
    price,
    taxInclusive: _readBool(rows.first, 'inclusive'),
  );
}

/// Batch lookup for repricing lines when the party changes.
Future<Map<String, PartyWiseRate>> readPartyWiseLastSaleUnitPricesForItems(
  Ref ref, {
  required String partyId,
  required Iterable<String> itemIds,
}) async {
  if (!ref.read(partyWiseItemRateEnabledProvider)) return const {};
  final trimmedParty = partyId.trim();
  if (trimmedParty.isEmpty) return const {};

  final ids = itemIds
      .map((id) => id.trim())
      .where((id) => id.isNotEmpty)
      .toSet();
  if (ids.isEmpty) return const {};

  final businessId = ref.read(currentBusinessProvider)?.id;
  if (businessId == null || businessId.isEmpty) return const {};

  final db = ref.read(appDatabaseProvider);
  final saleTypes = SalesConstants.saleUnitPriceHistoryDocumentTypes
      .map((t) => "'$t'")
      .join(', ');
  final idList = ids.map((id) => "'${id.replaceAll("'", "''")}'").join(', ');

  final rows = await db
      .customSelect(
        '''
SELECT item_id, price, inclusive FROM (
  SELECT
    l.item_id AS item_id,
    l.unit_price AS price,
    l.price_is_tax_inclusive AS inclusive,
    ROW_NUMBER() OVER (
      PARTITION BY l.item_id
      ORDER BY d.document_date DESC, l.created_at DESC
    ) AS rn
  FROM sales_document_lines_local AS l
  INNER JOIN sales_documents_local AS d ON d.id = l.sales_document_id
  WHERE l.business_id = ?1
    AND l.item_id IN ($idList)
    AND d.party_id = ?2
    AND l.is_deleted = 0
    AND d.is_deleted = 0
    AND d.status = 'finalized'
    AND d.document_type IN ($saleTypes)
) WHERE rn = 1
''',
        variables: [
          Variable<String>(businessId),
          Variable<String>(trimmedParty),
        ],
        readsFrom: {
          db.salesDocumentLinesLocal,
          db.salesDocumentsLocal,
        },
      )
      .get();

  final out = <String, PartyWiseRate>{};
  for (final row in rows) {
    final id = row.read<String>('item_id');
    final price = double.tryParse(row.read<String>('price')) ?? 0;
    if (price > 0) {
      out[id] = PartyWiseRate(price, taxInclusive: _readBool(row, 'inclusive'));
    }
  }
  return out;
}

/// Last purchase unit price for [partyId] + [itemId], or null if unknown.
Future<PartyWiseRate?> readPartyWiseLastPurchaseUnitPrice(
  Ref ref, {
  required String? partyId,
  required String itemId,
}) async {
  if (!ref.read(partyWiseItemRateEnabledProvider)) return null;
  final trimmedParty = partyId?.trim() ?? '';
  final trimmedItem = itemId.trim();
  if (trimmedParty.isEmpty || trimmedItem.isEmpty) return null;

  final businessId = ref.read(currentBusinessProvider)?.id;
  if (businessId == null || businessId.isEmpty) return null;

  final db = ref.read(appDatabaseProvider);
  final rows = await db
      .customSelect(
        '''
SELECT l.unit_price AS price, l.price_is_tax_inclusive AS inclusive
FROM purchase_document_lines_local AS l
INNER JOIN purchase_documents_local AS d ON d.id = l.purchase_document_id
WHERE l.business_id = ?1
  AND l.item_id = ?2
  AND d.party_id = ?3
  AND l.is_deleted = 0
  AND d.is_deleted = 0
  AND d.status = 'finalized'
  AND d.document_type = 'purchase_bill'
ORDER BY d.document_date DESC, l.created_at DESC
LIMIT 1
''',
        variables: [
          Variable<String>(businessId),
          Variable<String>(trimmedItem),
          Variable<String>(trimmedParty),
        ],
        readsFrom: {
          db.purchaseDocumentLinesLocal,
          db.purchaseDocumentsLocal,
        },
      )
      .get();

  if (rows.isEmpty) return null;
  final price = double.tryParse(rows.first.read<String>('price')) ?? 0;
  if (price <= 0) return null;
  return PartyWiseRate(
    price,
    taxInclusive: _readBool(rows.first, 'inclusive'),
  );
}

bool _readBool(QueryRow row, String column) {
  final raw = row.data[column];
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  return raw?.toString() == '1' || raw?.toString().toLowerCase() == 'true';
}
