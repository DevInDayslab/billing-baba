import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/inventory/data/inventory_stock_local_data_source.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

final transactionLifecycleServiceProvider =
    Provider<TransactionLifecycleService>((ref) {
      return TransactionLifecycleService(ref);
    });

class TransactionLifecycleService {
  TransactionLifecycleService(this._ref);

  final Ref _ref;
  static const _uuid = Uuid();

  Future<void> deleteTransaction({
    required String entityType,
    required String entityId,
  }) async {
    assertLicensedMutation();
    final businessId = _ref.read(currentBusinessProvider)?.id;
    if (businessId == null) return;

    final now = DateTime.now().toUtc();
    // Deleting a finalized document must also undo its stock movements, as the
    // server does; otherwise local quantities stay wrong until the next pull.
    if (entityType == 'sales_document' || entityType == 'purchase_document') {
      await InventoryStockLocalDataSource(
        _ref.read(appDatabaseProvider),
      ).reverseDocumentMovements(businessId: businessId, documentId: entityId);
    }
    await _tombstoneLocally(
      businessId: businessId,
      entityType: entityType,
      entityId: entityId,
      deletedAt: now,
    );

    final syncQueue = _ref.read(syncQueueProvider);
    await syncQueue.enqueueCommand(
      businessId: businessId,
      command: 'delete_transaction',
      commandId: _uuid.v4(),
      payload: {
        'entity_type': entityType,
        'entity_id': entityId,
      },
      entityType: entityType,
      entityId: entityId,
    );
  }

  /// Brings a deleted transaction back. Applied locally right away (including
  /// its stock effect) and queued so the server does the same.
  Future<void> restoreTransaction({
    required String entityType,
    required String entityId,
  }) async {
    assertLicensedMutation();
    final businessId = _ref.read(currentBusinessProvider)?.id;
    if (businessId == null) return;

    final db = _ref.read(appDatabaseProvider);
    await db.transaction(() async {
      await _setDeletedLocally(
        entityType: entityType,
        entityId: entityId,
        deleted: false,
        at: DateTime.now().toUtc(),
      );
      if (_isDocument(entityType)) {
        await InventoryStockLocalDataSource(db).restoreDocumentMovements(
          businessId: businessId,
          documentId: entityId,
        );
      }
      await _enqueue(
        businessId: businessId,
        command: 'restore_transaction',
        entityType: entityType,
        entityId: entityId,
      );
    });
  }

  /// Permanently removes a transaction that is already in the recycle bin.
  Future<void> purgeTransaction({
    required String entityType,
    required String entityId,
  }) async {
    assertLicensedMutation();
    final businessId = _ref.read(currentBusinessProvider)?.id;
    if (businessId == null) return;

    final db = _ref.read(appDatabaseProvider);
    await db.transaction(() async {
      await _removeLocally(
        businessId: businessId,
        entityType: entityType,
        entityId: entityId,
      );
      await _enqueue(
        businessId: businessId,
        command: 'purge_transaction',
        entityType: entityType,
        entityId: entityId,
      );
    });
  }

  bool _isDocument(String entityType) =>
      entityType == 'sales_document' || entityType == 'purchase_document';

  Future<void> _enqueue({
    required String businessId,
    required String command,
    required String entityType,
    required String entityId,
  }) {
    return _ref
        .read(syncQueueProvider)
        .enqueueCommand(
          businessId: businessId,
          command: command,
          commandId: _uuid.v4(),
          payload: {'entity_type': entityType, 'entity_id': entityId},
          entityType: entityType,
          entityId: entityId,
        );
  }

  Future<void> _removeLocally({
    required String businessId,
    required String entityType,
    required String entityId,
  }) async {
    final db = _ref.read(appDatabaseProvider);
    switch (entityType) {
      case 'sales_document':
        await (db.delete(
          db.salesDocumentLinesLocal,
        )..where((t) => t.salesDocumentId.equals(entityId))).go();
        await (db.delete(
          db.inventoryMovementsLocal,
        )..where((t) => t.documentId.equals(entityId))).go();
        await (db.delete(
          db.salesDocumentsLocal,
        )..where((t) => t.id.equals(entityId) & t.isDeleted.equals(true))).go();
      case 'purchase_document':
        await (db.delete(
          db.purchaseDocumentLinesLocal,
        )..where((t) => t.purchaseDocumentId.equals(entityId))).go();
        await (db.delete(
          db.inventoryMovementsLocal,
        )..where((t) => t.documentId.equals(entityId))).go();
        await (db.delete(
          db.purchaseDocumentsLocal,
        )..where((t) => t.id.equals(entityId) & t.isDeleted.equals(true))).go();
      case 'expense':
        await (db.delete(
          db.expensesLocal,
        )..where((t) => t.id.equals(entityId) & t.isDeleted.equals(true))).go();
      case 'other_income':
        await (db.delete(
          db.otherIncomesLocal,
        )..where((t) => t.id.equals(entityId) & t.isDeleted.equals(true))).go();
      case 'loan_transaction':
        await (db.delete(
          db.loanTransactionsLocal,
        )..where((t) => t.id.equals(entityId) & t.isDeleted.equals(true))).go();
      case 'payment':
        // Payments are not mirrored locally; the server owns them.
        break;
    }
  }

  Future<void> _tombstoneLocally({
    required String businessId,
    required String entityType,
    required String entityId,
    required DateTime deletedAt,
  }) {
    return _setDeletedLocally(
      entityType: entityType,
      entityId: entityId,
      deleted: true,
      at: deletedAt,
    );
  }

  /// Flips the soft-delete flag on the local row (no-op for payments, which
  /// have no local table).
  Future<void> _setDeletedLocally({
    required String entityType,
    required String entityId,
    required bool deleted,
    required DateTime at,
  }) async {
    final db = _ref.read(appDatabaseProvider);
    final flag = Value(deleted);
    final deletedAt = Value<DateTime?>(deleted ? at : null);
    switch (entityType) {
      case 'sales_document':
        await (db.update(
          db.salesDocumentsLocal,
        )..where((t) => t.id.equals(entityId))).write(
          SalesDocumentsLocalCompanion(
            isDeleted: flag,
            deletedAt: deletedAt,
            updatedAt: Value(at),
          ),
        );
      case 'purchase_document':
        await (db.update(
          db.purchaseDocumentsLocal,
        )..where((t) => t.id.equals(entityId))).write(
          PurchaseDocumentsLocalCompanion(
            isDeleted: flag,
            deletedAt: deletedAt,
            updatedAt: Value(at),
          ),
        );
      case 'expense':
        await (db.update(
          db.expensesLocal,
        )..where((t) => t.id.equals(entityId))).write(
          ExpensesLocalCompanion(
            isDeleted: flag,
            deletedAt: deletedAt,
            updatedAt: Value(at),
          ),
        );
      case 'other_income':
        await (db.update(
          db.otherIncomesLocal,
        )..where((t) => t.id.equals(entityId))).write(
          OtherIncomesLocalCompanion(
            isDeleted: flag,
            deletedAt: deletedAt,
            updatedAt: Value(at),
          ),
        );
      case 'loan_transaction':
        await (db.update(
          db.loanTransactionsLocal,
        )..where((t) => t.id.equals(entityId))).write(
          LoanTransactionsLocalCompanion(
            isDeleted: flag,
            deletedAt: deletedAt,
            updatedAt: Value(at),
          ),
        );
      case 'payment':
        break;
    }
  }
}
