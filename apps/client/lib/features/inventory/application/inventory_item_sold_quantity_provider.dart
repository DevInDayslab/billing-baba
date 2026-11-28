import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Net quantity sold per item from finalized sale documents in the last 90 days.
final itemQuantitySoldLast90DaysProvider = FutureProvider<Map<String, double>>((
  ref,
) async {
  final db = ref.watch(appDatabaseProvider);
  final businessId = ref.watch(currentBusinessProvider)?.id.trim() ?? '';

  final since = DateTime.now().subtract(const Duration(days: 90));
  final sinceDate = since.toIso8601String().substring(0, 10);

  final saleTypes = [
    SalesDocumentType.taxInvoice.apiValue,
    SalesDocumentType.billOfSupply.apiValue,
    SalesDocumentType.normalInvoice.apiValue,
    SalesDocumentType.pos.apiValue,
  ];

  final typePlaceholders = saleTypes.map((_) => '?').join(', ');
  final variables = <Variable>[
    Variable<String>(sinceDate),
    ...saleTypes.map(Variable<String>.new),
  ];

  var businessClause = '';
  if (businessId.isNotEmpty) {
    businessClause = 'AND d.business_id = ?';
    variables.add(Variable<String>(businessId));
  }

  final rows = await db.customSelect(
    '''
    SELECT l.item_id AS item_id, SUM(CAST(l.quantity AS REAL)) AS total_qty
    FROM sales_document_lines_local l
    INNER JOIN sales_documents_local d ON d.id = l.sales_document_id
    WHERE l.is_deleted = 0
      AND d.is_deleted = 0
      AND d.status NOT IN ('draft', 'cancelled')
      AND d.document_date >= ?
      AND d.document_type IN ($typePlaceholders)
      $businessClause
    GROUP BY l.item_id
    ''',
    variables: variables,
  ).get();

  return {
    for (final row in rows)
      row.read<String>('item_id'): row.read<double>('total_qty'),
  };
});
