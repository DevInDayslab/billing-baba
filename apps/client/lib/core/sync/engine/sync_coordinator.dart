import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/logging/logging_service.dart';
import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/sync/engine/device_identity.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/core/sync/engine/sync_pause_gate.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/models/sync_result.dart';
import 'package:billing_baba/core/sync/models/sync_state.dart';
import 'package:billing_baba/core/sync/network/sync_api.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/bank_accounts/data/bank_account_sync.dart';
import 'package:billing_baba/features/command_sync/application/document_row_backfill.dart';
import 'package:billing_baba/features/crm/data/crm_sync.dart';
import 'package:billing_baba/features/inventory/data/brand_sync.dart';
import 'package:billing_baba/features/inventory/data/category_sync.dart';
import 'package:billing_baba/features/inventory/data/godown_sync.dart';
import 'package:billing_baba/features/inventory/data/item_alternative_sync.dart';
import 'package:billing_baba/features/inventory/data/item_bom_sync.dart';
import 'package:billing_baba/features/inventory/data/item_supplier_sync.dart';
import 'package:billing_baba/features/inventory/data/item_sync.dart';
import 'package:billing_baba/features/inventory/data/item_tier_price_sync.dart';
import 'package:billing_baba/features/inventory/data/stock_level_sync.dart';
import 'package:billing_baba/features/inventory/data/unit_conversion_sync.dart';
import 'package:billing_baba/features/inventory/data/unit_sync.dart';
import 'package:billing_baba/features/loans/data/loan_sync.dart';
import 'package:billing_baba/features/other_income/data/other_income_sync.dart';
import 'package:billing_baba/features/parties/data/party_sync.dart';
import 'package:billing_baba/features/purchases/data/expense_sync.dart';
import 'package:billing_baba/features/purchases/data/purchase_document_sync.dart';
import 'package:billing_baba/features/sales/data/sales_document_sync.dart';
import 'package:billing_baba/features/settings/data/business_settings_sync.dart';
import 'package:billing_baba/features/settings/data/tax_rate_sync.dart';
import 'package:billing_baba/features/settings/data/withholding_tax_sync.dart';
import 'package:billing_baba/features/tasks/data/todo_sync.dart';
import 'package:billing_baba/shared/utils/jwt_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

typedef SyncStateEmitter =
    void Function(
      SyncState Function(SyncState current) update,
    );

/// Owns the synchronization workflow: register → status → bootstrap → push → pull.
class SyncCoordinator {
  SyncCoordinator({
    required this._api,
    required this._queue,
    required this._identity,
    required this._metadata,
    required this._storage,
    this._categorySync,
    this._brandSync,
    this._partySync,
    this._itemSync,
    this._itemSupplierSync,
    this._itemBomMaterialSync,
    this._itemBomCostSync,
    this._itemAlternativeSync,
    this._itemTierPriceSync,
    this._unitConversionSync,
    this._unitSync,
    this._taxRateSync,
    this._bankAccountSync,
    this._withholdingTaxSectionSync,
    this._withholdingTaxEntrySync,
    this._taxDepositSync,
    this._godownSync,
    this._businessSettingsSync,
    this._salesDocumentSync,
    this._purchaseDocumentSync,
    this._leadSync,
    this._leadActivitySync,
    this._contactSync,
    this._contactActivitySync,
    this._dealSync,
    this._expenseSync,
    this._expenseCategorySync,
    this._expenseItemSync,
    this._otherIncomeSync,
    this._incomeCategorySync,
    this._incomeItemSync,
    this._loanAccountSync,
    this._loanTransactionSync,
    this._stockLevelSync,
    this._todoSync,
    this.beforeRowPush,
    this._documentRowBackfill,
    Uuid? uuid,
    this.categoryEntityType = 'categories',
    this.brandEntityType = 'brands',
    this.partyEntityType = 'parties',
    this.itemEntityType = 'items',
    this.itemSuppliersEntityType = 'item_suppliers',
    this.itemBomMaterialsEntityType = 'item_bom_materials',
    this.itemBomCostsEntityType = 'item_bom_costs',
    this.itemAlternativesEntityType = 'item_alternatives',
    this.itemTierPricesEntityType = 'item_tier_prices',
    this.unitEntityType = 'unit_definitions',
    this.unitConversionsEntityType = 'unit_conversions',
    this.taxRateEntityType = 'tax_rates',
    this.bankAccountsEntityType = 'bank_accounts',
    this.withholdingTaxSectionsEntityType = 'withholding_tax_sections',
    this.withholdingTaxEntriesEntityType = 'withholding_tax_entries',
    this.taxDepositsEntityType = 'tax_deposits',
    this.godownEntityType = 'godowns',
    this.businessSettingsEntityType = 'business_settings',
    this.salesDocumentsEntityType = 'sales_documents',
    this.salesDocumentLinesEntityType = 'sales_document_lines',
    this.purchaseDocumentsEntityType = 'purchase_documents',
    this.purchaseDocumentLinesEntityType = 'purchase_document_lines',
    this.leadsEntityType = 'leads',
    this.leadActivitiesEntityType = 'lead_activities',
    this.contactsEntityType = 'contacts',
    this.contactActivitiesEntityType = 'contact_activities',
    this.dealsEntityType = 'deals',
    this.expensesEntityType = 'expenses',
    this.expenseCategoriesEntityType = 'expense_categories',
    this.expenseItemsEntityType = 'expense_items',
    this.otherIncomesEntityType = 'other_incomes',
    this.incomeCategoriesEntityType = 'income_categories',
    this.incomeItemsEntityType = 'income_items',
    this.loanAccountsEntityType = 'loan_accounts',
    this.loanTransactionsEntityType = 'loan_transactions',
    this.stockLevelsEntityType = 'stock_levels',
    this.todosEntityType = 'todos',
  }) : _uuid = uuid ?? const Uuid();

  final SyncApi _api;
  final SyncQueue _queue;
  final SyncDeviceIdentity _identity;
  final SyncMetadataStore _metadata;
  final StorageService _storage;
  final CategorySync? _categorySync;
  final BrandSync? _brandSync;
  final PartySync? _partySync;
  final ItemSync? _itemSync;
  final ItemSupplierSync? _itemSupplierSync;
  final ItemBomMaterialSync? _itemBomMaterialSync;
  final ItemBomCostSync? _itemBomCostSync;
  final ItemAlternativeSync? _itemAlternativeSync;
  final ItemTierPriceSync? _itemTierPriceSync;
  final UnitConversionSync? _unitConversionSync;
  final UnitSync? _unitSync;
  final TaxRateSync? _taxRateSync;
  final BankAccountSync? _bankAccountSync;
  final WithholdingTaxSectionSync? _withholdingTaxSectionSync;
  final WithholdingTaxEntrySync? _withholdingTaxEntrySync;
  final TaxDepositSync? _taxDepositSync;
  final GodownSync? _godownSync;
  final BusinessSettingsSync? _businessSettingsSync;
  final SalesDocumentSync? _salesDocumentSync;
  final PurchaseDocumentSync? _purchaseDocumentSync;
  final LeadSync? _leadSync;
  final LeadActivitySync? _leadActivitySync;
  final ContactSync? _contactSync;
  final ContactActivitySync? _contactActivitySync;
  final DealSync? _dealSync;
  final ExpenseSync? _expenseSync;
  final ExpenseCategorySync? _expenseCategorySync;
  final ExpenseItemSync? _expenseItemSync;
  final OtherIncomeSync? _otherIncomeSync;
  final IncomeCategorySync? _incomeCategorySync;
  final IncomeItemSync? _incomeItemSync;
  final LoanAccountSync? _loanAccountSync;
  final LoanTransactionSync? _loanTransactionSync;
  final StockLevelSync? _stockLevelSync;
  final TodoSync? _todoSync;
  final Future<void> Function(String businessId)? beforeRowPush;
  final DocumentRowBackfill? _documentRowBackfill;
  final Uuid _uuid;
  final String categoryEntityType;
  final String brandEntityType;
  final String partyEntityType;
  final String itemEntityType;
  final String itemSuppliersEntityType;
  final String itemBomMaterialsEntityType;
  final String itemBomCostsEntityType;
  final String itemAlternativesEntityType;
  final String itemTierPricesEntityType;
  final String unitEntityType;
  final String unitConversionsEntityType;
  final String taxRateEntityType;
  final String bankAccountsEntityType;
  final String withholdingTaxSectionsEntityType;
  final String withholdingTaxEntriesEntityType;
  final String taxDepositsEntityType;
  final String godownEntityType;
  final String businessSettingsEntityType;
  final String salesDocumentsEntityType;
  final String salesDocumentLinesEntityType;
  final String purchaseDocumentsEntityType;
  final String purchaseDocumentLinesEntityType;
  final String leadsEntityType;
  final String leadActivitiesEntityType;
  final String contactsEntityType;
  final String contactActivitiesEntityType;
  final String dealsEntityType;
  final String expensesEntityType;
  final String expenseCategoriesEntityType;
  final String expenseItemsEntityType;
  final String otherIncomesEntityType;
  final String incomeCategoriesEntityType;
  final String incomeItemsEntityType;
  final String loanAccountsEntityType;
  final String loanTransactionsEntityType;
  final String stockLevelsEntityType;
  final String todosEntityType;

  String get _pullEntityTypes =>
      '$categoryEntityType,$brandEntityType,$partyEntityType,$itemEntityType,'
      '$itemSuppliersEntityType,$itemBomMaterialsEntityType,$itemBomCostsEntityType,$itemAlternativesEntityType,$itemTierPricesEntityType,$unitEntityType,$unitConversionsEntityType,$taxRateEntityType,$bankAccountsEntityType,$withholdingTaxSectionsEntityType,$withholdingTaxEntriesEntityType,$taxDepositsEntityType,$godownEntityType,'
      '$businessSettingsEntityType,$salesDocumentsEntityType,'
      '$salesDocumentLinesEntityType,$purchaseDocumentsEntityType,'
      '$purchaseDocumentLinesEntityType,$leadsEntityType,'
      '$leadActivitiesEntityType,$contactsEntityType,'
      '$contactActivitiesEntityType,$dealsEntityType,'
      '$expensesEntityType,$expenseCategoriesEntityType,$expenseItemsEntityType,'
      '$otherIncomesEntityType,$incomeCategoriesEntityType,$incomeItemsEntityType,'
      '$loanAccountsEntityType,$loanTransactionsEntityType,'
      '$stockLevelsEntityType,$todosEntityType';

  bool _isRowEntity(String? type) =>
      type == categoryEntityType ||
      type == brandEntityType ||
      type == partyEntityType ||
      type == itemEntityType ||
      type == itemSuppliersEntityType ||
      type == itemBomMaterialsEntityType ||
      type == itemBomCostsEntityType ||
      type == itemAlternativesEntityType ||
      type == itemTierPricesEntityType ||
      type == unitEntityType ||
      type == unitConversionsEntityType ||
      type == taxRateEntityType ||
      type == bankAccountsEntityType ||
      type == withholdingTaxSectionsEntityType ||
      type == withholdingTaxEntriesEntityType ||
      type == taxDepositsEntityType ||
      type == godownEntityType ||
      type == businessSettingsEntityType ||
      type == salesDocumentsEntityType ||
      type == salesDocumentLinesEntityType ||
      type == purchaseDocumentsEntityType ||
      type == purchaseDocumentLinesEntityType ||
      type == leadsEntityType ||
      type == leadActivitiesEntityType ||
      type == contactsEntityType ||
      type == contactActivitiesEntityType ||
      type == dealsEntityType ||
      type == expensesEntityType ||
      type == expenseCategoriesEntityType ||
      type == expenseItemsEntityType ||
      type == otherIncomesEntityType ||
      type == incomeCategoriesEntityType ||
      type == incomeItemsEntityType ||
      type == loanAccountsEntityType ||
      type == loanTransactionsEntityType ||
      type == todosEntityType;

  bool _busy = false;

  bool get isBusy => _busy;
  int _lastMaxPushMutations = 100;

  int get lastMaxPushMutations => _lastMaxPushMutations;

  /// Runs one full sync pass. Returns a [SyncResult].
  Future<SyncResult> orchestrate({
    required SyncState currentState,
    required SyncStateEmitter emit,
  }) async {
    if (_busy) {
      return SyncResult(
        success: true,
        completedAt: DateTime.now().toUtc(),
        message: 'Sync already in progress',
      );
    }
    _busy = true;

    var rowsUploaded = 0;
    var rowsDownloaded = 0;
    var conflicts = 0;
    var failures = 0;

    try {
      if (SyncPauseGate.instance.isPaused) {
        return SyncResult.noop(message: 'Sync paused during business switch');
      }

      final accessToken = await _storage.readSecure(StorageKeys.accessToken);
      if (JwtUtils.businessId(accessToken) == null) {
        emit(
          (s) => s.copyWith(
            lifecycle: SyncLifecycleState.idle,
            lastResultMessage: 'No company selected — sync skipped',
            clearError: true,
          ),
        );
        return SyncResult.noop(message: 'No company selected — sync skipped');
      }

      final syncGeneration = SyncPauseGate.instance.generation;

      if (currentState.connectivity == SyncConnectivityStatus.offline) {
        emit(
          (s) => s.copyWith(
            lifecycle: SyncLifecycleState.offline,
            lastResultMessage: 'Offline — sync skipped',
            errorMessage: 'Device is offline',
          ),
        );
        return SyncResult.noop(message: 'Offline — sync skipped');
      }

      emit(
        (s) => s.copyWith(
          lifecycle: SyncLifecycleState.syncing,
          lastResultMessage: 'Synchronizing…',
          clearError: true,
        ),
      );

      final deviceId = await _identity.deviceId();
      final appVersion = await _identity.appVersion();

      try {
        await _api.registerDevice(
          deviceId: deviceId,
          platform: _identity.platform(),
          appVersion: appVersion,
          deviceName: _identity.deviceName(),
        );
      } on Object catch (error) {
        return _finishFailure(
          emit: emit,
          error: error,
          context: 'registerDevice',
        );
      }

      late final Map<String, dynamic> statusPayload;
      try {
        statusPayload = await _api.status(
          deviceId: deviceId,
          appVersion: appVersion,
        );
      } on Object catch (error) {
        return _finishFailure(
          emit: emit,
          error: error,
          context: 'status',
        );
      }

      final businessId = _storage.read(StorageKeys.lastOpenedBusinessId);
      if (businessId == null || businessId.isEmpty) {
        emit(
          (s) => s.copyWith(
            lifecycle: SyncLifecycleState.idle,
            lastResultMessage: 'No business selected',
            errorMessage: 'No business selected',
          ),
        );
        return SyncResult(
          success: false,
          completedAt: DateTime.now().toUtc(),
          message: 'No business selected',
          errorCount: 1,
        );
      }

      final serverSchema = _readInt(statusPayload['schema_version']);
      _lastMaxPushMutations =
          _readInt(statusPayload['max_push_mutations']) ?? 100;
      final supportedPushEntities = _readSupportedPushEntities(statusPayload);
      final pullCursor = _metadata.pullCursorFor(businessId);
      final bootstrappedAt = _metadata.bootstrappedAtFor(businessId);
      final lastServerSchemaVersion = _metadata.lastServerSchemaVersionFor(
        businessId,
      );
      final needsBootstrap = _needsBootstrap(
        businessId: businessId,
        pullCursor: pullCursor,
        bootstrappedAt: bootstrappedAt,
        localSchemaVersion: _metadata.localSchemaVersion,
        lastServerSchemaVersion: lastServerSchemaVersion,
        serverSchemaVersion: serverSchema,
      );

      await _queue.resetRunningToPending(businessId: businessId);
      await _queue.requeueRetryableFailures(businessId: businessId);
      await beforeRowPush?.call(businessId);

      // Empty DB / no cursor → pull from epoch until done.
      if (needsBootstrap) {
        try {
          await _metadata.setPullCursorFor(businessId, epochSyncCursor());
          final downloaded = await _pullAll(
            businessId: businessId,
            deviceId: deviceId,
            appVersion: appVersion,
            syncGeneration: syncGeneration,
          );
          rowsDownloaded += downloaded;
          await _metadata.setBootstrappedAtFor(
            businessId,
            DateTime.now().toUtc(),
          );
          if (serverSchema != null) {
            await _metadata.setLastServerSchemaVersionFor(
              businessId,
              serverSchema,
            );
          }
        } on Object catch (error) {
          return _finishFailure(
            emit: emit,
            error: error,
            context: 'bootstrap',
          );
        }
      }

      emit((s) => s.copyWith(lastResultMessage: 'Uploading local changes…'));
      try {
        const maxRowPushPasses = 3;
        for (var pass = 0; pass < maxRowPushPasses; pass++) {
          await beforeRowPush?.call(businessId);
          await _queue.remediateDuplicateRowJobsByEntity(
            businessId: businessId,
          );

          final pending = await _safePendingJobs(businessId: businessId);
          var rowJobs = pending
              .where(
                (j) =>
                    j.kind == SyncQueueKind.row &&
                    j.businessId == businessId &&
                    _isRowEntity(j.entityType) &&
                    supportedPushEntities.contains(j.entityType) &&
                    j.status == SyncQueueStatus.pending,
              )
              .toList();
          if (rowJobs.isEmpty) break;

          rowJobs = _sortRowJobsForPush(rowJobs);
          rowJobs = await _queue.remediateDuplicateUnitCreates(
            businessId: businessId,
            jobs: rowJobs,
          );

          var uploadedThisPass = 0;
          for (
            var offset = 0;
            offset < rowJobs.length;
            offset += _lastMaxPushMutations
          ) {
            if (SyncPauseGate.instance.isStale(syncGeneration)) {
              return SyncResult.noop(
                message: 'Sync aborted during business switch',
              );
            }
            final chunkEnd = (offset + _lastMaxPushMutations).clamp(
              0,
              rowJobs.length,
            );
            final chunk = rowJobs.sublist(offset, chunkEnd);
            for (final subChunk in _splitRowJobsForOrderedPush(chunk)) {
              final pushStats = await _pushRowJobs(
                deviceId: deviceId,
                appVersion: appVersion,
                jobs: subChunk,
                businessId: businessId,
              );
              uploadedThisPass += pushStats.uploaded;
              rowsUploaded += pushStats.uploaded;
              conflicts += pushStats.conflicts;
              failures += pushStats.failures;
            }
          }
          await _queue.clearCompleted(businessId: businessId);

          if (pass + 1 >= maxRowPushPasses) break;

          final refreshed = await _safePendingJobs(businessId: businessId);
          final pendingLineRows = refreshed.any(
            (j) =>
                j.kind == SyncQueueKind.row &&
                j.businessId == businessId &&
                (j.entityType == 'sales_document_lines' ||
                    j.entityType == 'purchase_document_lines') &&
                j.status == SyncQueueStatus.pending,
          );
          if (!pendingLineRows && uploadedThisPass == 0) break;
        }
      } on Object catch (error) {
        return _finishFailure(
          emit: emit,
          error: error,
          context: 'push',
        );
      }

      emit((s) => s.copyWith(lastResultMessage: 'Downloading updates…'));
      try {
        final downloaded = await _pullAll(
          businessId: businessId,
          deviceId: deviceId,
          appVersion: appVersion,
          syncGeneration: syncGeneration,
        );
        rowsDownloaded += downloaded;
      } on Object catch (error) {
        return _finishFailure(
          emit: emit,
          error: error,
          context: 'pull',
        );
      }

      final remaining = await _safePendingJobs(businessId: businessId);
      final message =
          'Sync complete (push=$rowsUploaded, pull=$rowsDownloaded, '
          'conflicts=$conflicts, failures=$failures)';

      try {
        LoggingService.instance.info('SyncCoordinator: $message');
      } on Object {
        // Logging may be unavailable in unit tests without dotenv.
      }

      final result = SyncResult(
        success: failures == 0,
        completedAt: DateTime.now().toUtc(),
        message: message,
        acceptedCount: rowsUploaded,
        downloadedCount: rowsDownloaded,
        conflictCount: conflicts,
        errorCount: failures,
      );

      emit(
        (s) => s.copyWith(
          lifecycle: SyncLifecycleState.idle,
          lastSyncTime: result.completedAt,
          pendingJobs: remaining.length,
          lastResultMessage: message,
          lastDownloadedCount: rowsDownloaded,
          clearError: true,
          clearRunningJob: true,
        ),
      );
      return result;
    } finally {
      _busy = false;
    }
  }

  void dispose() {}

  bool _needsBootstrap({
    required String? businessId,
    required String? pullCursor,
    required DateTime? bootstrappedAt,
    required int localSchemaVersion,
    required int? lastServerSchemaVersion,
    required int? serverSchemaVersion,
  }) {
    if (businessId == null || businessId.isEmpty) return true;
    if (bootstrappedAt == null || pullCursor == null || pullCursor.isEmpty) {
      return true;
    }
    if (serverSchemaVersion != null &&
        lastServerSchemaVersion != null &&
        serverSchemaVersion > lastServerSchemaVersion) {
      return true;
    }
    if (serverSchemaVersion != null &&
        serverSchemaVersion > localSchemaVersion &&
        lastServerSchemaVersion == null) {
      return true;
    }
    return false;
  }

  Future<({int uploaded, int conflicts, int failures})> _pushRowJobs({
    required String deviceId,
    required String appVersion,
    required List<SyncJob> jobs,
    required String businessId,
  }) async {
    var uploaded = 0;
    var conflicts = 0;
    var failures = 0;

    final pushJobs = await _queue.remediateInvalidLineEntityIds(jobs);

    final mutations = <Map<String, dynamic>>[];
    for (final job in pushJobs) {
      await _queue.markRunning(job.id);
      mutations.add({
        'mutation_id': job.mutationId,
        'kind': 'row',
        'entity_type': job.entityType,
        'entity_id': job.entityId,
        'operation': job.operation.wire,
        'base_sync_version': SyncJob.readBaseSyncVersion(job.payload),
        'payload': SyncJob.domainOnly(job.payload),
        'client_updated_at': SyncJob.readClientUpdatedAt(job.payload),
      });
    }

    final response = await _api.push(
      deviceId: deviceId,
      appVersion: appVersion,
      body: {
        'device_id': deviceId,
        'client_batch_id': _uuid.v4(),
        'mutations': mutations,
      },
    );

    final byMutation = {for (final job in pushJobs) job.mutationId: job};

    for (final item in _asList(response['accepted'])) {
      final mutationId = item['mutation_id']?.toString();
      final job = mutationId == null ? null : byMutation[mutationId];
      if (job == null) continue;
      final syncVersion = _readInt(item['sync_version']) ?? 1;
      final updatedAt =
          DateTime.tryParse(
            item['server_updated_at']?.toString() ?? '',
          )?.toUtc() ??
          DateTime.now().toUtc();
      await _applyAck(
        entityType: job.entityType,
        entityId: job.entityId ?? '',
        syncVersion: syncVersion,
        updatedAt: updatedAt,
        deviceId: deviceId,
      );
      await _queue.markCompleted(job.id);
      uploaded += 1;
      if (job.entityId != null) {
        await _retryLinesAfterHeaderAck(
          businessId: businessId,
          entityType: job.entityType,
          documentId: job.entityId!,
        );
      }
    }

    for (final item in _asList(response['replayed'])) {
      final mutationId = item['mutation_id']?.toString();
      final job = mutationId == null ? null : byMutation[mutationId];
      if (job == null) continue;
      final syncVersion = _readInt(item['sync_version']);
      if (syncVersion != null && job.entityId != null) {
        final updatedAt =
            DateTime.tryParse(
              item['server_updated_at']?.toString() ?? '',
            )?.toUtc() ??
            DateTime.now().toUtc();
        await _applyAck(
          entityType: job.entityType,
          entityId: job.entityId!,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      }
      await _queue.markCompleted(job.id);
      uploaded += 1;
    }

    final rebaseJobs = <SyncJob>[];
    for (final item in _asList(response['conflicts'])) {
      final mutationId = item['mutation_id']?.toString();
      final job = mutationId == null ? null : byMutation[mutationId];
      if (job == null) continue;
      if (_isDocumentAlreadyFinalizedRowConflict(item, job)) {
        await _queue.cancel(job.id);
        continue;
      }
      final serverVersion = _readInt(
        item['server_sync_version'] ?? item['sync_version'],
      );
      final rebaseCount = SyncJob.readConflictRebaseCount(job.payload);
      final canRebase =
          serverVersion != null &&
          item['server_payload'] != null &&
          rebaseCount < 1;
      if (canRebase) {
        // Keep local money fields; retry once against the server version.
        final rebased = await _queue.rebaseConflictAndRetry(
          jobId: job.id,
          baseSyncVersion: serverVersion,
          rebaseCount: rebaseCount + 1,
        );
        if (rebased != null) rebaseJobs.add(rebased);
        continue;
      }
      await _queue.markConflict(job.id, reason: jsonEncode(item));
      conflicts += 1;
    }

    for (final item in _asList(response['errors'])) {
      final mutationId = item['mutation_id']?.toString();
      final job = mutationId == null ? null : byMutation[mutationId];
      if (job == null) continue;
      if (_isDocumentAlreadyFinalizedRowConflict(item, job)) {
        await _queue.cancel(job.id);
        continue;
      }
      if (_isUnrecoverableLineRowError(item, job)) {
        await _queue.cancel(job.id);
        continue;
      }
      if (await _remediateLineRowPushError(
        item: item,
        job: job,
        businessId: businessId,
      )) {
        continue;
      }
      if (job.entityType == 'unit_definitions' &&
          (_isDuplicateUnitPushError(item) ||
              _isDuplicateUnitValidationFailed(item))) {
        await _queue.cancel(job.id);
        continue;
      }
      final retryAt =
          _isTransientPushError(item) ||
              await _queue.isLatestMutationForEntity(job)
          ? _nextRetryAt(job.attemptCount)
          : null;
      await _queue.markFailed(
        job.id,
        reason: item['message']?.toString() ?? jsonEncode(item),
        nextRetryAt: retryAt,
      );
      failures += 1;
    }

    if (rebaseJobs.isNotEmpty) {
      final retried = await _pushRowJobs(
        deviceId: deviceId,
        appVersion: appVersion,
        jobs: rebaseJobs,
        businessId: businessId,
      );
      uploaded += retried.uploaded;
      conflicts += retried.conflicts;
      failures += retried.failures;
    }

    return (uploaded: uploaded, conflicts: conflicts, failures: failures);
  }

  /// One-time stock_levels bootstrap when stockLevelsReconciledAt is unset.
  ///
  /// Uses epoch cursor and stock_levels-only entity filter so rows older than the
  /// shared pull cursor are still received. Does not advance the global cursor.
  Future<int> _pullStockLevelsFromEpoch({
    required String businessId,
    required String deviceId,
    required String appVersion,
    required int syncGeneration,
  }) async {
    if (_stockLevelSync == null) return 0;
    if (_metadata.stockLevelsReconciledAtFor(businessId) != null) return 0;

    var downloaded = 0;
    var cursor = epochSyncCursor();
    var pages = 0;
    const maxPages = 50;
    const limit = 500;

    while (pages < maxPages) {
      if (SyncPauseGate.instance.isStale(syncGeneration)) {
        return downloaded;
      }

      pages += 1;
      final response = await _api.pull(
        deviceId: deviceId,
        appVersion: appVersion,
        cursor: cursor,
        limit: limit,
        entityTypes: stockLevelsEntityType,
      );

      if (SyncPauseGate.instance.isStale(syncGeneration)) {
        return downloaded;
      }

      final changes = _asList(response['changes']);
      downloaded += await _applyPullChanges(
        changes: changes,
        businessId: businessId,
      );

      final next = response['next_cursor']?.toString();
      if (next != null && next.isNotEmpty) {
        cursor = next;
      }

      final hasMore = response['has_more'] == true;
      if (!hasMore || changes.isEmpty) break;
    }

    await _metadata.setStockLevelsReconciledAtFor(
      businessId,
      DateTime.now().toUtc(),
    );
    return downloaded;
  }

  Future<int> _pullAll({
    required String businessId,
    required String deviceId,
    required String appVersion,
    required int syncGeneration,
  }) async {
    var downloaded = await _pullStockLevelsFromEpoch(
      businessId: businessId,
      deviceId: deviceId,
      appVersion: appVersion,
      syncGeneration: syncGeneration,
    );
    var cursor = _metadata.pullCursorFor(businessId) ?? epochSyncCursor();
    var pages = 0;
    const maxPages = 50;

    while (pages < maxPages) {
      if (SyncPauseGate.instance.isStale(syncGeneration)) {
        return downloaded;
      }

      pages += 1;
      final response = await _api.pull(
        deviceId: deviceId,
        appVersion: appVersion,
        cursor: cursor,
        limit: 200,
        entityTypes: _pullEntityTypes,
      );

      if (SyncPauseGate.instance.isStale(syncGeneration)) {
        return downloaded;
      }

      final changes = _asList(response['changes']);
      downloaded += await _applyPullChanges(
        changes: changes,
        businessId: businessId,
      );

      final next = response['next_cursor']?.toString();
      if (next != null && next.isNotEmpty) {
        cursor = next;
        await _metadata.setPullCursorFor(businessId, next);
      }

      final hasMore = response['has_more'] == true;
      if (!hasMore || changes.isEmpty) break;
    }

    return downloaded;
  }

  Future<int> _applyPullChanges({
    required List<Map<String, dynamic>> changes,
    required String businessId,
  }) async {
    var downloaded = 0;
    for (final change in changes) {
      final entityType = change['entity_type']?.toString();
      final entityId = change['entity_id']?.toString();
      if (entityType == null || entityId == null) continue;

      final syncVersion = _readInt(change['sync_version']) ?? 1;
      final updatedAt =
          DateTime.tryParse(
            change['updated_at']?.toString() ?? '',
          )?.toUtc() ??
          DateTime.now().toUtc();
      final isDeleted = change['is_deleted'] == true;
      final deletedAt = DateTime.tryParse(
        change['deleted_at']?.toString() ?? '',
      )?.toUtc();
      final payload = change['payload'];
      final payloadMap = payload is Map<String, dynamic>
          ? payload
          : (payload is Map ? Map<String, dynamic>.from(payload) : null);

      await _applyChange(
        entityType: entityType,
        businessId: businessId,
        entityId: entityId,
        syncVersion: syncVersion,
        updatedAt: updatedAt,
        isDeleted: isDeleted,
        deletedAt: deletedAt,
        deviceId: change['device_id']?.toString(),
        payload: payloadMap,
      );
      if (!isDeleted) downloaded += 1;
    }
    return downloaded;
  }

  Future<void> _applyChange({
    required String entityType,
    required String businessId,
    required String entityId,
    required int syncVersion,
    required DateTime updatedAt,
    required bool isDeleted,
    DateTime? deletedAt,
    String? deviceId,
    Map<String, dynamic>? payload,
  }) async {
    switch (entityType) {
      case 'categories':
        await _categorySync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'brands':
        await _brandSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'parties':
        await _partySync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'items':
        await _itemSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'item_suppliers':
        await _itemSupplierSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'item_bom_materials':
        await _itemBomMaterialSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'item_bom_costs':
        await _itemBomCostSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'item_alternatives':
        await _itemAlternativeSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'item_tier_prices':
        await _itemTierPriceSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'unit_definitions':
        await _unitSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'unit_conversions':
        await _unitConversionSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'tax_rates':
        await _taxRateSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'bank_accounts':
        await _bankAccountSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'withholding_tax_sections':
        await _withholdingTaxSectionSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'withholding_tax_entries':
        await _withholdingTaxEntrySync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'tax_deposits':
        await _taxDepositSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'godowns':
        await _godownSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'business_settings':
        await _businessSettingsSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'sales_documents':
      case 'sales_document_lines':
        await _salesDocumentSync?.applyChange(
          businessId: businessId,
          entityType: entityType,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'purchase_documents':
      case 'purchase_document_lines':
        await _purchaseDocumentSync?.applyChange(
          businessId: businessId,
          entityType: entityType,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'leads':
        await _leadSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'lead_activities':
        await _leadActivitySync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'contacts':
        await _contactSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'contact_activities':
        await _contactActivitySync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'deals':
        await _dealSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'expenses':
        await _expenseSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'expense_categories':
        await _expenseCategorySync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'expense_items':
        await _expenseItemSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'other_incomes':
        await _otherIncomeSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'income_categories':
        await _incomeCategorySync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'income_items':
        await _incomeItemSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'loan_accounts':
        await _loanAccountSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'loan_transactions':
        await _loanTransactionSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'stock_levels':
        await _stockLevelSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      case 'todos':
        await _todoSync?.applyChange(
          businessId: businessId,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          isDeleted: isDeleted,
          deletedAt: deletedAt,
          deviceId: deviceId,
          payload: payload,
        );
      default:
        // Unknown entity — ignore until that entity ships.
        break;
    }
  }

  Future<void> _applyAck({
    required String entityType,
    required String entityId,
    required int syncVersion,
    required DateTime updatedAt,
    String? deviceId,
  }) async {
    switch (entityType) {
      case 'categories':
        await _categorySync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'brands':
        await _brandSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'parties':
        await _partySync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'items':
        await _itemSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'item_suppliers':
        await _itemSupplierSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'item_bom_materials':
        await _itemBomMaterialSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'item_bom_costs':
        await _itemBomCostSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'item_alternatives':
        await _itemAlternativeSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'item_tier_prices':
        await _itemTierPriceSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'unit_definitions':
        await _unitSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'unit_conversions':
        await _unitConversionSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'tax_rates':
        await _taxRateSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'bank_accounts':
        await _bankAccountSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'godowns':
        await _godownSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'business_settings':
        await _businessSettingsSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'sales_documents':
      case 'sales_document_lines':
        await _salesDocumentSync?.updateAckMeta(
          entityType: entityType,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'purchase_documents':
      case 'purchase_document_lines':
        await _purchaseDocumentSync?.updateAckMeta(
          entityType: entityType,
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'leads':
        await _leadSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'lead_activities':
        await _leadActivitySync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'contacts':
        await _contactSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'contact_activities':
        await _contactActivitySync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'deals':
        await _dealSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'expenses':
        await _expenseSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'expense_categories':
        await _expenseCategorySync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'expense_items':
        await _expenseItemSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'other_incomes':
        await _otherIncomeSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'income_categories':
        await _incomeCategorySync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'income_items':
        await _incomeItemSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'loan_accounts':
        await _loanAccountSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'loan_transactions':
        await _loanTransactionSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      case 'todos':
        await _todoSync?.updateAckMeta(
          entityId: entityId,
          syncVersion: syncVersion,
          updatedAt: updatedAt,
          deviceId: deviceId,
        );
      default:
        break;
    }
  }

  Future<SyncResult> _finishFailure({
    required SyncStateEmitter emit,
    required Object error,
    required String context,
  }) {
    final auth = _isAuthFailure(error);
    final lifecycle = auth
        ? SyncLifecycleState.needsAuthentication
        : SyncLifecycleState.failed;
    final detail = _formatSyncError(error);
    final message = '$context failed: $detail';
    emit(
      (s) => s.copyWith(
        lifecycle: lifecycle,
        lastResultMessage: message,
        errorMessage: message,
        clearRunningJob: true,
      ),
    );
    return Future.value(
      SyncResult(
        success: false,
        completedAt: DateTime.now().toUtc(),
        message: message,
        errorCount: 1,
      ),
    );
  }

  Future<List<SyncJob>> _safePendingJobs({required String businessId}) async {
    try {
      return await _queue.listPending(businessId: businessId);
    } on Object {
      return const [];
    }
  }

  static DateTime _nextRetryAt(int attemptCount) {
    const baseSeconds = [1, 2, 4, 8, 16, 32];
    final index = attemptCount.clamp(0, baseSeconds.length - 1);
    return DateTime.now().toUtc().add(Duration(seconds: baseSeconds[index]));
  }

  static bool _isTransientPushError(Map<String, dynamic> item) {
    final code = item['code']?.toString().toUpperCase() ?? '';
    return code.contains('TIMEOUT') ||
        code.contains('BUSY') ||
        code.contains('UNAVAILABLE') ||
        code.contains('NETWORK');
  }

  static bool _isDocumentAlreadyFinalizedRowConflict(
    Map<String, dynamic> item,
    SyncJob job,
  ) {
    if (item['code']?.toString() != 'DOCUMENT_ALREADY_FINALIZED') return false;
    return job.entityType == 'sales_document_lines' ||
        job.entityType == 'purchase_document_lines' ||
        job.entityType == 'sales_documents' ||
        job.entityType == 'purchase_documents';
  }

  /// Permanent line/header row errors — drop job so sync can complete.
  static bool _isUnrecoverableLineRowError(
    Map<String, dynamic> item,
    SyncJob job,
  ) {
    final message = item['message']?.toString().toLowerCase() ?? '';

    if (job.entityType != 'sales_document_lines' &&
        job.entityType != 'purchase_document_lines' &&
        job.entityType != 'sales_documents' &&
        job.entityType != 'purchase_documents') {
      return false;
    }

    return message.contains('line sync is supported');
  }

  Future<bool> _remediateLineRowPushError({
    required Map<String, dynamic> item,
    required SyncJob job,
    required String businessId,
  }) async {
    final missingParent = _missingParentDocumentId(item, job);
    if (missingParent != null) {
      if (job.entityType == 'sales_document_lines' &&
          _salesDocumentSync != null) {
        await _salesDocumentSync!.resetHeaderSyncAck(missingParent);
      } else if (job.entityType == 'purchase_document_lines' &&
          _purchaseDocumentSync != null) {
        await _purchaseDocumentSync!.resetHeaderSyncAck(missingParent);
      }
      await _documentRowBackfill?.ensureHeaderForDocument(
        businessId: businessId,
        documentId: missingParent,
        isSales: job.entityType == 'sales_document_lines',
      );
      await _queue.retry(job.id);
      return true;
    }

    if (_isLineDuplicateOnServer(item, job)) {
      await _queue.cancel(job.id);
      final entityId = job.entityId;
      final now = DateTime.now().toUtc();
      if (entityId != null) {
        if (job.entityType == 'sales_document_lines' &&
            _salesDocumentSync != null) {
          await _salesDocumentSync!.updateAckMeta(
            entityType: job.entityType,
            entityId: entityId,
            syncVersion: 1,
            updatedAt: now,
          );
        } else if (job.entityType == 'purchase_document_lines' &&
            _purchaseDocumentSync != null) {
          await _purchaseDocumentSync!.updateAckMeta(
            entityType: job.entityType,
            entityId: entityId,
            syncVersion: 1,
            updatedAt: now,
          );
        }
      }
      return true;
    }

    if (_isLineMissingItemFk(item, job)) {
      await _documentRowBackfill?.ensureItemsForPendingLineRows(businessId);
      await _queue.retry(job.id);
      return true;
    }

    return false;
  }

  static bool _isLineDuplicateOnServer(
    Map<String, dynamic> item,
    SyncJob job,
  ) {
    if (job.entityType != 'sales_document_lines' &&
        job.entityType != 'purchase_document_lines') {
      return false;
    }
    if (item['code']?.toString() != 'VALIDATION_FAILED') return false;
    final message = item['message']?.toString().toLowerCase() ?? '';
    return message.contains('duplicate') ||
        message.contains('unique') ||
        message.contains('already exists');
  }

  static bool _isLineMissingItemFk(Map<String, dynamic> item, SyncJob job) {
    if (job.entityType != 'sales_document_lines' &&
        job.entityType != 'purchase_document_lines') {
      return false;
    }
    if (item['code']?.toString() != 'VALIDATION_FAILED') return false;
    final message = item['message']?.toString().toLowerCase() ?? '';
    return message.contains('foreign key') &&
        (message.contains('item_id') || message.contains('items'));
  }

  /// When the server has no draft header but local header ack exists.
  static String? _missingParentDocumentId(
    Map<String, dynamic> item,
    SyncJob job,
  ) {
    if (item['code']?.toString() != 'NOT_FOUND') return null;
    final message = item['message']?.toString().toLowerCase() ?? '';
    if (!message.contains('parent') && !message.contains('document not found')) {
      return null;
    }
    if (job.entityType == 'sales_document_lines') {
      final domain = SyncJob.domainOnly(job.payload);
      return domain['sales_document_id']?.toString() ??
          job.payload['sales_document_id']?.toString();
    }
    if (job.entityType == 'purchase_document_lines') {
      final domain = SyncJob.domainOnly(job.payload);
      return domain['purchase_document_id']?.toString() ??
          job.payload['purchase_document_id']?.toString();
    }
    return null;
  }

  static bool _isDuplicateUnitPushError(Map<String, dynamic> item) {
    final message = item['message']?.toString().toLowerCase() ?? '';
    return message.contains('unit_definitions') &&
        (message.contains('unique') ||
            message.contains('duplicate') ||
            message.contains('uq_unit_definitions'));
  }

  static bool _isDuplicateUnitValidationFailed(Map<String, dynamic> item) {
    if (item['code']?.toString() != 'VALIDATION_FAILED') return false;
    final message = item['message']?.toString().toLowerCase() ?? '';
    if (!message.contains('unit_definitions')) return false;
    return message.contains('unique') ||
        message.contains('duplicate') ||
        message.contains('uq_unit_definitions') ||
        message.contains('already exists');
  }

  Future<void> _retryLinesAfterHeaderAck({
    required String businessId,
    required String entityType,
    required String documentId,
  }) async {
    if (entityType == 'sales_documents') {
      await _queue.retryFailedLinesForDocument(
        businessId: businessId,
        documentId: documentId,
        isSales: true,
      );
    } else if (entityType == 'purchase_documents') {
      await _queue.retryFailedLinesForDocument(
        businessId: businessId,
        documentId: documentId,
        isSales: false,
      );
    }
  }

  /// Pushes deps → headers → other rows → lines within one HTTP chunk.
  static List<List<SyncJob>> _splitRowJobsForOrderedPush(List<SyncJob> jobs) {
    final deps = <SyncJob>[];
    final headers = <SyncJob>[];
    final middle = <SyncJob>[];
    final lines = <SyncJob>[];
    for (final job in jobs) {
      final rank = _rowPushSortRank(job.entityType);
      if (rank == 0) {
        deps.add(job);
      } else if (rank == 2) {
        lines.add(job);
      } else if (job.entityType == 'sales_documents' ||
          job.entityType == 'purchase_documents') {
        headers.add(job);
      } else {
        middle.add(job);
      }
    }
    return [
      if (deps.isNotEmpty) deps,
      if (headers.isNotEmpty) headers,
      if (middle.isNotEmpty) middle,
      if (lines.isNotEmpty) lines,
    ];
  }

  static int _rowPushSortRank(String entityType) {
    switch (entityType) {
      case 'parties':
      case 'items':
      case 'categories':
      case 'brands':
      case 'unit_definitions':
      case 'unit_conversions':
      case 'tax_rates':
      case 'godowns':
        return 0;
      case 'sales_documents':
      case 'purchase_documents':
        return 1;
      case 'sales_document_lines':
      case 'purchase_document_lines':
        return 2;
      default:
        return 1;
    }
  }

  static List<SyncJob> _sortRowJobsForPush(List<SyncJob> jobs) {
    final sorted = List<SyncJob>.from(jobs);
    sorted.sort((a, b) {
      final rank = _rowPushSortRank(
        a.entityType,
      ).compareTo(_rowPushSortRank(b.entityType));
      if (rank != 0) return rank;
      final priority = a.priority.value.compareTo(b.priority.value);
      if (priority != 0) return priority;
      return a.createdAt.compareTo(b.createdAt);
    });
    return sorted;
  }

  static List<Map<String, dynamic>> _asList(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map<dynamic, dynamic>>()
        .map(Map<String, dynamic>.from)
        .toList();
  }

  static int? _readInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  /// Entity types the server accepts on `/sync/push` (from `/sync/status`).
  ///
  /// Intersects with [_clientPushableEntityTypes] so a server that advertises
  /// entities before push validation supports them does not poison the batch.
  static Set<String> _readSupportedPushEntities(
    Map<String, dynamic> statusPayload,
  ) {
    final raw = statusPayload['supported_entities'];
    if (raw is List) {
      final fromServer = raw
          .map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toSet();
      if (fromServer.isNotEmpty) {
        return fromServer.intersection(_clientPushableEntityTypes);
      }
    }
    return _clientPushableEntityTypes;
  }

  /// Row entity types this client build can push (must match server push schema).
  static const Set<String> _clientPushableEntityTypes = {
    'categories',
    'brands',
    'parties',
    'items',
    'item_suppliers',
    'item_bom_materials',
    'item_bom_costs',
    'item_tier_prices',
    'item_alternatives',
    'unit_definitions',
    'unit_conversions',
    'tax_rates',
    'bank_accounts',
    'godowns',
    'leads',
    'lead_activities',
    'contacts',
    'contact_activities',
    'deals',
    'expense_categories',
    'expense_items',
    'expenses',
    'income_categories',
    'income_items',
    'other_incomes',
    'loan_accounts',
    'loan_transactions',
    'business_settings',
    'sales_documents',
    'sales_document_lines',
    'purchase_documents',
    'purchase_document_lines',
    'todos',
  };

  /// Exposed for unit tests verifying inventory child-entity push coverage.
  @visibleForTesting
  static Set<String> get clientPushableEntityTypesForTest =>
      _clientPushableEntityTypes;

  static bool _isAuthFailure(Object error) {
    if (error is DioException) {
      final code = error.response?.statusCode;
      if (code == 401 || code == 403) return true;
      final apiCode = ApiErrorParser.errorCode(error);
      if (apiCode == 'AUTH_EXPIRED' ||
          apiCode == 'UNAUTHORIZED' ||
          apiCode == 'INVALID_TOKEN') {
        return true;
      }
    }
    final text = error.toString().toLowerCase();
    return text.contains('401') ||
        text.contains('unauthorized') ||
        text.contains('forbidden');
  }

  static String _formatSyncError(Object error) {
    if (error is DioException) {
      final validation = ApiErrorParser.firstValidationDetail(error);
      if (validation != null && validation.isNotEmpty) {
        return validation;
      }
      return ApiErrorParser.userFacingMessage(error);
    }
    return error.toString();
  }
}
