import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CompanyListLocalStats {
  const CompanyListLocalStats({
    this.createdAt,
    this.salesLastWeek = 0,
    this.lastTransactionAt,
  });

  final DateTime? createdAt;
  final double salesLastWeek;

  /// When the most recent (non-draft, non-cancelled) sales transaction was recorded.
  final DateTime? lastTransactionAt;
}

/// Offline sales totals and created dates keyed by business id for the company list.
final companyListLocalStatsProvider =
    FutureProvider<Map<String, CompanyListLocalStats>>((ref) async {
      final db = ref.watch(appDatabaseProvider);

      final since = DateTime.now().subtract(const Duration(days: 7));
      final sinceDate = since.toIso8601String().substring(0, 10);

      final saleTypes = [
        SalesDocumentType.taxInvoice.apiValue,
        SalesDocumentType.billOfSupply.apiValue,
        SalesDocumentType.normalInvoice.apiValue,
        SalesDocumentType.pos.apiValue,
      ];
      final returnType = SalesDocumentType.salesReturn.apiValue;

      final typePlaceholders = saleTypes.map((_) => '?').join(', ');

      final salesRows = await db
          .customSelect(
            '''
    SELECT d.business_id AS business_id,
           SUM(
             CASE
               WHEN d.document_type = ? THEN -CAST(d.total_amount AS REAL)
               ELSE CAST(d.total_amount AS REAL)
             END
           ) AS total_sales
    FROM sales_documents_local d
    WHERE d.is_deleted = 0
      AND d.status NOT IN ('draft', 'cancelled')
      AND d.document_date >= ?
      AND (
        d.document_type IN ($typePlaceholders)
        OR d.document_type = ?
      )
    GROUP BY d.business_id
    ''',
            variables: [
              Variable<String>(returnType),
              Variable<String>(sinceDate),
              ...saleTypes.map(Variable<String>.new),
              Variable<String>(returnType),
            ],
          )
          .get();

      final createdRows = await db.customSelect(
        '''
    SELECT business_id AS business_id, MIN(created_at) AS created_at
    FROM business_settings_local
    WHERE is_deleted = 0
    GROUP BY business_id
    ''',
      ).get();

      final lastTxnRows = await db.customSelect(
        '''
    SELECT business_id AS business_id, MAX(created_at) AS last_at
    FROM sales_documents_local
    WHERE is_deleted = 0
      AND status NOT IN ('draft', 'cancelled')
    GROUP BY business_id
    ''',
      ).get();
      final lastTxnById = <String, DateTime>{};
      for (final row in lastTxnRows) {
        final at = row.read<DateTime?>('last_at');
        if (at != null) lastTxnById[row.read<String>('business_id')] = at;
      }

      final stats = <String, CompanyListLocalStats>{};

      for (final row in createdRows) {
        final id = row.read<String>('business_id');
        final created = row.read<DateTime?>('created_at');
        stats[id] = CompanyListLocalStats(
          createdAt: created,
          lastTransactionAt: lastTxnById[id],
        );
      }

      for (final row in salesRows) {
        final id = row.read<String>('business_id');
        final total = row.read<double>('total_sales');
        final existing = stats[id];
        stats[id] = CompanyListLocalStats(
          createdAt: existing?.createdAt,
          salesLastWeek: total < 0 ? 0 : total,
          lastTransactionAt: existing?.lastTransactionAt ?? lastTxnById[id],
        );
      }

      return stats;
    });
