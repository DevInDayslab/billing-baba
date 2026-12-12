import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/recycle_bin/models/recycle_bin_item.dart';
import 'package:drift/drift.dart';

class RecycleBinLocalDataSource {
  RecycleBinLocalDataSource(this._db);

  final AppDatabase _db;

  /// Everything deleted on this device (or already pulled) that is still
  /// within the retention window. Payments are server-only and not included.
  Future<List<RecycleBinItem>> listDeleted({required String businessId}) async {
    final now = DateTime.now().toUtc();
    final cutoff = now.subtract(
      const Duration(days: RecycleBinItem.retentionDays),
    );
    final partyNames = await _partyNames(businessId);
    String? partyName(String? id) => id == null ? null : partyNames[id];

    final items = <RecycleBinItem>[];

    // Drafts are hard-deleted by the server, never kept in the recycle bin.
    final sales =
        await (_db.select(_db.salesDocumentsLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.isDeleted.equals(true) &
                  t.status.equals('draft').not() &
                  t.deletedAt.isBiggerOrEqualValue(cutoff),
            ))
            .get();
    for (final row in sales) {
      items.add(
        RecycleBinItem(
          entityType: 'sales_document',
          entityId: row.id,
          label: row.documentNumber ?? row.documentType,
          subtype: row.documentType,
          partyName: partyName(row.partyId),
          amount: row.totalAmount,
          transactionDate: row.documentDate,
          deletedAt: row.deletedAt!,
          daysRemaining: RecycleBinItem.daysLeft(row.deletedAt!, now),
        ),
      );
    }

    final purchases =
        await (_db.select(_db.purchaseDocumentsLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.isDeleted.equals(true) &
                  t.status.equals('draft').not() &
                  t.deletedAt.isBiggerOrEqualValue(cutoff),
            ))
            .get();
    for (final row in purchases) {
      items.add(
        RecycleBinItem(
          entityType: 'purchase_document',
          entityId: row.id,
          label: row.documentNumber ?? row.documentType,
          subtype: row.documentType,
          partyName: partyName(row.partyId),
          amount: row.totalAmount,
          transactionDate: row.documentDate,
          deletedAt: row.deletedAt!,
          daysRemaining: RecycleBinItem.daysLeft(row.deletedAt!, now),
        ),
      );
    }

    final expenses =
        await (_db.select(_db.expensesLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.isDeleted.equals(true) &
                  t.deletedAt.isBiggerOrEqualValue(cutoff),
            ))
            .get();
    for (final row in expenses) {
      items.add(
        RecycleBinItem(
          entityType: 'expense',
          entityId: row.id,
          label: row.description ?? 'Expense',
          partyName: partyName(row.partyId),
          amount: row.amount,
          transactionDate: row.expenseDate,
          deletedAt: row.deletedAt!,
          daysRemaining: RecycleBinItem.daysLeft(row.deletedAt!, now),
        ),
      );
    }

    final incomes =
        await (_db.select(_db.otherIncomesLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.isDeleted.equals(true) &
                  t.deletedAt.isBiggerOrEqualValue(cutoff),
            ))
            .get();
    for (final row in incomes) {
      items.add(
        RecycleBinItem(
          entityType: 'other_income',
          entityId: row.id,
          label: row.description ?? 'Other Income',
          amount: row.amount,
          transactionDate: row.incomeDate,
          deletedAt: row.deletedAt!,
          daysRemaining: RecycleBinItem.daysLeft(row.deletedAt!, now),
        ),
      );
    }

    final loans =
        await (_db.select(_db.loanTransactionsLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.isDeleted.equals(true) &
                  t.deletedAt.isBiggerOrEqualValue(cutoff),
            ))
            .get();
    for (final row in loans) {
      items.add(
        RecycleBinItem(
          entityType: 'loan_transaction',
          entityId: row.id,
          label: row.description ?? row.transactionType,
          subtype: row.transactionType,
          amount: row.principalAmount,
          transactionDate: row.transactionDate,
          deletedAt: row.deletedAt!,
          daysRemaining: RecycleBinItem.daysLeft(row.deletedAt!, now),
        ),
      );
    }

    items.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
    return items;
  }

  Future<Map<String, String>> _partyNames(String businessId) async {
    final rows = await (_db.select(
      _db.partiesLocal,
    )..where((t) => t.businessId.equals(businessId))).get();
    return {for (final row in rows) row.id: row.name};
  }
}
