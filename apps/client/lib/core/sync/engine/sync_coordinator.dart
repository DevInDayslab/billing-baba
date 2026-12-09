import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/logging/logging_service.dart';
import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/network/offline_utils.dart';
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

/// Pushes queued commands, reporting each server version it wrote.
typedef CommandPush =
    Future<SyncResult> Function(
      void Function(String entityType, String entityId, int syncVersion)
      onAcked,
    );

/// Running totals for one sync pass.
class _SyncPass {
  _SyncPass(this.generation);

  final int generation;
  int uploaded = 0;
  int downloaded = 0;
  int conflicts = 0;
  int failures = 0;
  final changed = <String>{};

  /// True once a business switch has made this pass's work unsafe.
  bool get isStale => SyncPauseGate.instance.isStale(generation);
}

class _PushRound {
  int accepted = 0;
  final rebased = <SyncJob>[];
  final retryable = <({SyncJob job, String reason})>[];
}

/// Owns the synchronization workflow: register → status → bootstrap → push → pull.
class SyncCoordinator {
  SyncCoordinator({
    required this._api,
    required this._queue,
    required this._identity,
    required this._metadata,
    required this._storage,
    this._database,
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
  final AppDatabase? _database;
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

  /// Pushes finalize/delete commands. Runs after rows and before the pull, so
  /// one pass uploads a bill, finalizes it and downloads the result.
  CommandPush? commandPush;

  static const _statusTtl = Duration(minutes: 5);
  final _statusCache = <String, ({DateTime at, Map<String, dynamic> body})>{};

  /// Server versions this device just wrote, keyed by `type:id`. Their pulled
  /// rows are applied even though the version matches, so server-side
  /// normalisation (names, numbers) reaches the device that made the change.
  final _awaitingEcho = <String, int>{};

  /// The server re-sends rows from its last few seconds on purpose. Remember
  /// them briefly so they are not rewritten (and screens not reloaded).
  static const _redeliveryMemory = Duration(minutes: 1);
  final _recentlyApplied = <String, ({int version, DateTime at})>{};

  /// Runs one full sync pass: register → status → push rows → push commands →
  /// pull. Returns a [SyncResult].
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
    final pass = _SyncPass(SyncPauseGate.instance.generation);

    try {
      if (SyncPauseGate.instance.isPaused) {
        return SyncResult.noop(message: 'Sync paused during business switch');
      }

      final accessToken = await _storage.readSecure(StorageKeys.accessToken);
      final tokenBusinessId = JwtUtils.businessId(accessToken);
      if (tokenBusinessId == null) {
        emit(
          (s) => s.copyWith(
            lifecycle: SyncLifecycleState.idle,
            lastResultMessage: 'No company selected — sync skipped',
            clearError: true,
          ),
        );
        return SyncResult.noop(message: 'No company selected — sync skipped');
      }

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
      // The token decides which business the server reads and writes. Never
      // send one business's queue with another's token mid-switch.
      if (_looksLikeUuid(businessId) &&
          businessId.toLowerCase() != tokenBusinessId.toLowerCase()) {
        return SyncResult.noop(message: 'Company switch in progress');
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

      // Device registration is a persistent server-side upsert: do it once per
      // business / app version / 12h instead of on every sync (saves a full
      // round trip per pass).
      if (!_metadata.isDeviceRegisteredRecently(
        tokenBusinessId,
        appVersion: appVersion,
      )) {
        try {
          await _api.registerDevice(
            deviceId: deviceId,
            platform: _identity.platform(),
            appVersion: appVersion,
            deviceName: _identity.deviceName(),
          );
          await _metadata.markDeviceRegistered(tokenBusinessId, appVersion);
        } on Object catch (error) {
          return await _finishError(emit, pass, businessId, error, 'register');
        }
      }

      late final Map<String, dynamic> statusPayload;
      try {
        statusPayload = await _status(
          businessId: businessId,
          deviceId: deviceId,
          appVersion: appVersion,
        );
      } on Object catch (error) {
        return await _finishError(emit, pass, businessId, error, 'status');
      }

      final serverSchema = _readInt(statusPayload['schema_version']);
      _lastMaxPushMutations =
          _readInt(statusPayload['max_push_mutations']) ?? 100;
      final supportedPushEntities = _readSupportedPushEntities(statusPayload);
      final needsBootstrap = _needsBootstrap(
        businessId: businessId,
        pullCursor: _metadata.pullCursorFor(businessId),
        bootstrappedAt: _metadata.bootstrappedAtFor(businessId),
        localSchemaVersion: _metadata.localSchemaVersion,
        lastServerSchemaVersion: _metadata.lastServerSchemaVersionFor(
          businessId,
        ),
        serverSchemaVersion: serverSchema,
      );

      await _queue.resetRunningToPending(businessId: businessId);

      // A failed upload must not stop this device receiving other changes.
      ({Object error, String context})? uploadFailure;
      try {
        await _pushRows(
          pass: pass,
          businessId: businessId,
          deviceId: deviceId,
          appVersion: appVersion,
          supported: supportedPushEntities,
          emit: emit,
        );
        final push = commandPush;
        if (push != null && !pass.isStale) {
          final result = await push((entityType, entityId, version) {
            _awaitingEcho['$entityType:$entityId'] = version;
          });
          pass.uploaded += result.acceptedCount;
          pass.conflicts += result.conflictCount;
          pass.failures += result.errorCount;
        }
      } on Object catch (error) {
        if (_isTransientSyncTransportError(error) || pass.isStale) {
          return await _finishDeferred(emit, pass, businessId);
        }
        uploadFailure = (error: error, context: 'push');
      }

      if (pass.isStale) {
        return await _finishDeferred(emit, pass, businessId);
      }

      emit((s) => s.copyWith(lastResultMessage: 'Downloading updates…'));
      try {
        // No cursor, or the server schema moved: download from the start. An
        // interrupted first download keeps its cursor and resumes.
        final cursor = _metadata.pullCursorFor(businessId);
        final interruptedBootstrap =
            _metadata.bootstrappedAtFor(businessId) == null &&
            cursor != null &&
            cursor.isNotEmpty;
        if (needsBootstrap && !interruptedBootstrap) {
          await _metadata.setPullCursorFor(businessId, epochSyncCursor());
        }
        final complete = await _pullAll(
          pass: pass,
          businessId: businessId,
          deviceId: deviceId,
          appVersion: appVersion,
        );
        if (needsBootstrap && complete) {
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
        }
      } on Object catch (error) {
        if (_isTransientSyncTransportError(error) || pass.isStale) {
          return await _finishDeferred(emit, pass, businessId);
        }
        return await _finishError(emit, pass, businessId, error, 'pull');
      }

      if (uploadFailure != null) {
        return await _finishError(
          emit,
          pass,
          businessId,
          uploadFailure.error,
          uploadFailure.context,
        );
      }

      await _queue.clearCompleted(businessId: businessId);
      final counts = await _queueCounts(businessId);
      final message =
          'Sync complete (push=${pass.uploaded}, pull=${pass.downloaded}, '
          'conflicts=${pass.conflicts}, failures=${pass.failures})';

      try {
        LoggingService.instance.info('SyncCoordinator: $message');
      } on Object {
        // Logging may be unavailable in unit tests without dotenv.
      }

      final result = SyncResult(
        success: pass.failures == 0,
        completedAt: DateTime.now().toUtc(),
        message: message,
        acceptedCount: pass.uploaded,
        downloadedCount: pass.downloaded,
        conflictCount: pass.conflicts,
        errorCount: pass.failures,
      );

      emit(
        (s) => _withPassData(s, pass).copyWith(
          lifecycle: SyncLifecycleState.idle,
          lastSyncTime: result.completedAt,
          pendingJobs: counts.pending,
          attentionCount: counts.attention,
          lastResultMessage: message,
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

  Future<Map<String, dynamic>> _status({
    required String businessId,
    required String deviceId,
    required String appVersion,
  }) async {
    final cached = _statusCache[businessId];
    if (cached != null && DateTime.now().difference(cached.at) < _statusTtl) {
      return cached.body;
    }
    final body = await _api.status(
      deviceId: deviceId,
      appVersion: appVersion,
    );
    _statusCache[businessId] = (at: DateTime.now(), body: body);
    return body;
  }

  // ---------------------------------------------------------------- push --

  /// Stays under the server's 1 MiB batch limit.
  static const _maxPushBytes = 900 * 1024;

  Future<void> _pushRows({
    required _SyncPass pass,
    required String businessId,
    required String deviceId,
    required String appVersion,
    required Set<String> supported,
    required SyncStateEmitter emit,
  }) async {
    await _queue.compactRowJobs(businessId: businessId);
    final now = DateTime.now().toUtc();
    var jobs = [
      for (final job in await _queue.listUnresolved(businessId: businessId))
        if (job.kind == SyncQueueKind.row &&
            _isRowEntity(job.entityType) &&
            supported.contains(job.entityType) &&
            _isDue(job, now))
          job,
    ];
    if (jobs.isEmpty) return;

    emit((s) => s.copyWith(lastResultMessage: 'Uploading local changes…'));
    jobs = await _queue.remediateInvalidLineEntityIds(jobs);

    // Extra rounds send rebased conflicts, and changes that failed only
    // because something they depend on was later in the queue.
    var conflictRounds = 0;
    var dependencyRetryDone = false;
    while (jobs.isNotEmpty && !pass.isStale) {
      final round = _PushRound();
      for (final chunk in _chunks(jobs)) {
        if (pass.isStale) return;
        await _sendChunk(
          pass: pass,
          round: round,
          deviceId: deviceId,
          appVersion: appVersion,
          jobs: chunk,
        );
      }

      final next = <SyncJob>[];
      conflictRounds += 1;
      for (final job in round.rebased) {
        if (conflictRounds <= 3) {
          next.add(job);
        } else {
          await _fail(pass, job, 'Another device keeps changing this record');
        }
      }
      for (final failure in round.retryable) {
        if (!dependencyRetryDone && round.accepted > 0) {
          next.add(failure.job);
        } else {
          await _fail(pass, failure.job, failure.reason);
        }
      }
      if (round.retryable.isNotEmpty) dependencyRetryDone = true;
      jobs = next;
    }
  }

  bool _isDue(SyncJob job, DateTime now) {
    // Older builds parked clashing built-in units with the raw reply as the
    // error. Sending them again is safe and now resolves itself.
    if (job.status == SyncQueueStatus.conflict &&
        job.entityType == unitEntityType &&
        job.operation == SyncQueueOperation.create &&
        (job.lastError?.startsWith('{') ?? false)) {
      return true;
    }
    return switch (job.status) {
      SyncQueueStatus.pending || SyncQueueStatus.failed =>
        job.nextRetryAt == null || !job.nextRetryAt!.isAfter(now),
      _ => false,
    };
  }

  Iterable<List<SyncJob>> _chunks(List<SyncJob> jobs) sync* {
    var chunk = <SyncJob>[];
    var bytes = 0;
    for (final job in jobs) {
      final size = utf8.encode(jsonEncode(job.payload)).length + 256;
      if (chunk.isNotEmpty &&
          (chunk.length >= _lastMaxPushMutations ||
              bytes + size > _maxPushBytes)) {
        yield chunk;
        chunk = <SyncJob>[];
        bytes = 0;
      }
      chunk.add(job);
      bytes += size;
    }
    if (chunk.isNotEmpty) yield chunk;
  }

  Future<void> _sendChunk({
    required _SyncPass pass,
    required _PushRound round,
    required String deviceId,
    required String appVersion,
    required List<SyncJob> jobs,
  }) async {
    final mutations = <Map<String, dynamic>>[];
    for (final job in jobs) {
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

    final Map<String, dynamic> response;
    try {
      response = await _api.push(
        deviceId: deviceId,
        appVersion: appVersion,
        body: {
          'device_id': deviceId,
          'client_batch_id': _uuid.v4(),
          'mutations': mutations,
        },
      );
    } on DioException catch (error) {
      // The whole batch was refused. Narrow it down so one bad change cannot
      // hold back every other one forever.
      final status = error.response?.statusCode;
      if (status != 400 && status != 413 && status != 422) rethrow;
      if (jobs.length > 1) {
        final half = jobs.length ~/ 2;
        for (final part in [jobs.sublist(0, half), jobs.sublist(half)]) {
          await _sendChunk(
            pass: pass,
            round: round,
            deviceId: deviceId,
            appVersion: appVersion,
            jobs: part,
          );
        }
      } else {
        await _block(pass, jobs.single, _formatSyncError(error));
      }
      return;
    }

    final byMutation = {for (final job in jobs) job.mutationId: job};
    SyncJob? take(Map<String, dynamic> item) =>
        byMutation.remove(item['mutation_id']?.toString());

    for (final item in [
      ..._asList(response['accepted']),
      ..._asList(response['replayed']),
    ]) {
      final job = take(item);
      if (job == null) continue;
      final syncVersion = _readInt(item['sync_version']);
      if (syncVersion != null && syncVersion > 0 && job.entityId != null) {
        await _applyAck(
          entityType: job.entityType,
          entityId: job.entityId!,
          syncVersion: syncVersion,
          updatedAt: _readDate(item['server_updated_at']),
          deviceId: deviceId,
        );
        _awaitingEcho['${job.entityType}:${job.entityId}'] = syncVersion;
      }
      await _queue.markCompleted(job.id);
      pass.uploaded += 1;
      round.accepted += 1;
    }

    for (final item in _asList(response['conflicts'])) {
      final job = take(item);
      if (job != null) await _resolveConflict(pass, round, job, item);
    }

    for (final item in _asList(response['errors'])) {
      final job = take(item);
      if (job != null) await _handlePushError(pass, round, job, item);
    }

    // Anything the server did not mention goes back in line.
    for (final job in byMutation.values) {
      await _queue.retry(job.id);
    }
  }

  /// Conflict policy:
  /// - a record deleted on the server stays deleted;
  /// - a finalized document is the server's;
  /// - otherwise the latest upload wins.
  Future<void> _resolveConflict(
    _SyncPass pass,
    _PushRound round,
    SyncJob job,
    Map<String, dynamic> item,
  ) async {
    final code = item['code']?.toString();
    final serverVersion = _readInt(
      item['server_sync_version'] ?? item['sync_version'],
    );
    final rawPayload = item['server_payload'];
    final serverPayload = rawPayload is Map
        ? Map<String, dynamic>.from(rawPayload)
        : null;
    final entityId = job.entityId;

    final duplicateOf = item['duplicate_of']?.toString();
    if (duplicateOf != null &&
        duplicateOf != entityId &&
        serverVersion != null &&
        serverPayload != null &&
        _isSameUnit(job, serverPayload)) {
      await _adoptServerUnit(
        pass,
        job,
        duplicateOf,
        serverVersion,
        item,
        serverPayload,
      );
      return;
    }

    // Built-in units have the same id on every device, so another device's
    // upload makes the server report the row as a duplicate of itself.
    if (duplicateOf != null &&
        duplicateOf == entityId &&
        serverVersion != null &&
        serverPayload != null &&
        _isSameUnit(job, serverPayload)) {
      await _applyServerRow(job, serverVersion, item, serverPayload);
      await _queue.markCompleted(job.id);
      pass.changed.add(job.entityType);
      return;
    }

    if (duplicateOf != null && duplicateOf != entityId) {
      await _block(
        pass,
        job,
        item['message']?.toString() ?? 'A matching record already exists',
      );
      return;
    }

    if (code == 'DOCUMENT_ALREADY_FINALIZED') {
      if (serverPayload != null && serverVersion != null && entityId != null) {
        await _applyServerRow(job, serverVersion, item, serverPayload);
        pass.changed.add(job.entityType);
      }
      await _queue.markCompleted(job.id);
      pass.conflicts += 1;
      return;
    }

    if (serverVersion == null || entityId == null) {
      await _block(pass, job, item['message']?.toString() ?? jsonEncode(item));
      return;
    }

    final deletedOnServer =
        code == 'CONFLICT' &&
        item.containsKey('server_payload') &&
        serverPayload == null;
    if (deletedOnServer) {
      if (job.operation != SyncQueueOperation.delete) {
        await _applyServerRow(job, serverVersion, item, null);
        pass.changed.add(job.entityType);
        pass.conflicts += 1;
      }
      await _queue.markCompleted(job.id);
      return;
    }

    final rebased = await _queue.rewriteRowJob(
      jobId: job.id,
      // The server already has the row, so a create becomes an update.
      operation: job.operation == SyncQueueOperation.create
          ? SyncQueueOperation.update
          : job.operation,
      baseSyncVersion: serverVersion,
    );
    if (rebased != null) round.rebased.add(rebased);
  }

  bool _isSameUnit(SyncJob job, Map<String, dynamic> serverPayload) =>
      job.entityType == unitEntityType &&
      job.operation == SyncQueueOperation.create &&
      job.payload['name']?.toString().trim().toLowerCase() ==
          serverPayload['name']?.toString().trim().toLowerCase();

  /// Every device creates the built-in units for itself. When the business
  /// already has one by that name, use it instead of reporting a duplicate.
  Future<void> _adoptServerUnit(
    _SyncPass pass,
    SyncJob job,
    String serverId,
    int serverVersion,
    Map<String, dynamic> item,
    Map<String, dynamic> serverPayload,
  ) async {
    final oldId = job.entityId!;
    await _queue.markCompleted(job.id);
    await _queue.replaceQueuedId(
      businessId: job.businessId,
      oldId: oldId,
      newId: serverId,
      moveRecord: false,
    );
    await _unitSync?.replaceUnitId(
      businessId: job.businessId,
      oldId: oldId,
      newId: serverId,
      keepRow: false,
    );
    await _applyChange(
      entityType: job.entityType,
      businessId: job.businessId,
      entityId: serverId,
      syncVersion: serverVersion,
      updatedAt: _readDate(item['server_updated_at']),
      isDeleted: false,
      payload: serverPayload,
    );
    pass.changed.add(job.entityType);
  }

  /// Built-in units were given the same id in every business, but ids are
  /// unique across the server. Give this business's copy its own.
  Future<void> _rekeyUnit(_PushRound round, SyncJob job) async {
    final oldId = job.entityId!;
    final newId = _uuid.v5(
      Namespace.url.value,
      'billing-baba.unit.${job.businessId}.$oldId',
    );
    await _queue.replaceQueuedId(
      businessId: job.businessId,
      oldId: oldId,
      newId: newId,
      moveRecord: true,
    );
    await _unitSync?.replaceUnitId(
      businessId: job.businessId,
      oldId: oldId,
      newId: newId,
      keepRow: true,
    );
    final moved = await _queue.rewriteRowJob(
      jobId: job.id,
      operation: SyncQueueOperation.create,
      baseSyncVersion: 0,
    );
    if (moved != null) round.rebased.add(moved);
  }

  Future<void> _applyServerRow(
    SyncJob job,
    int serverVersion,
    Map<String, dynamic> item,
    Map<String, dynamic>? payload,
  ) async {
    // Local edits kept the old version, so step below the server's to let the
    // applier accept the row.
    await _applyAck(
      entityType: job.entityType,
      entityId: job.entityId!,
      syncVersion: serverVersion - 1,
      updatedAt: _readDate(item['server_updated_at']),
    );
    await _applyChange(
      entityType: job.entityType,
      businessId: job.businessId,
      entityId: job.entityId!,
      syncVersion: serverVersion,
      updatedAt: _readDate(item['server_updated_at']),
      isDeleted: payload == null,
      payload: payload,
    );
  }

  static const _permanentErrorCodes = {
    'DUPLICATE',
    'FORBIDDEN',
    'PULL_ONLY_ENTITY',
    'NOT_IMPLEMENTED',
  };

  Future<void> _handlePushError(
    _SyncPass pass,
    _PushRound round,
    SyncJob job,
    Map<String, dynamic> item,
  ) async {
    final code = item['code']?.toString().toUpperCase() ?? '';
    final message = item['message']?.toString() ?? jsonEncode(item);

    if (code == 'NOT_FOUND' && message == 'Row not found') {
      if (job.operation == SyncQueueOperation.delete) {
        await _queue.markCompleted(job.id);
        return;
      }
      if (job.operation == SyncQueueOperation.update) {
        // The server never received the create: send the row as new.
        final recreated = await _queue.rewriteRowJob(
          jobId: job.id,
          operation: SyncQueueOperation.create,
          baseSyncVersion: 0,
        );
        if (recreated != null) round.rebased.add(recreated);
        return;
      }
    }

    if (code == 'ID_TAKEN') {
      if (job.entityType == unitEntityType && job.entityId != null) {
        await _rekeyUnit(round, job);
      } else {
        await _block(pass, job, message);
      }
      return;
    }

    if (_permanentErrorCodes.contains(code)) {
      await _block(pass, job, message);
      return;
    }
    round.retryable.add((job: job, reason: message));
  }

  /// Retries later with backoff.
  Future<void> _fail(_SyncPass pass, SyncJob job, String reason) async {
    await _queue.markFailed(
      job.id,
      reason: reason,
      nextRetryAt: SyncJob.nextRetryAfter(job.attemptCount),
    );
    pass.failures += 1;
  }

  /// Parks a change until the user edits the record again or taps Retry.
  Future<void> _block(_SyncPass pass, SyncJob job, String reason) async {
    await _queue.markConflict(job.id, reason: reason);
    pass.conflicts += 1;
  }

  // ---------------------------------------------------------------- pull --

  /// One-time stock_levels bootstrap when stockLevelsReconciledAt is unset.
  ///
  /// Uses epoch cursor and stock_levels-only entity filter so rows older than the
  /// shared pull cursor are still received. Does not advance the global cursor.
  Future<void> _pullStockLevelsFromEpoch({
    required _SyncPass pass,
    required String businessId,
    required String deviceId,
    required String appVersion,
  }) async {
    if (_stockLevelSync == null) return;
    if (_metadata.stockLevelsReconciledAtFor(businessId) != null) return;

    final complete = await _pullPages(
      pass: pass,
      businessId: businessId,
      deviceId: deviceId,
      appVersion: appVersion,
      cursor: epochSyncCursor(),
      entityTypes: stockLevelsEntityType,
    );
    if (!complete) return;

    await _metadata.setStockLevelsReconciledAtFor(
      businessId,
      DateTime.now().toUtc(),
    );
  }

  /// Server maximum is 500 (default 200): fewer pages = fewer round trips.
  static const _pullPageLimit = 500;

  /// Backstop against a server that never stops reporting more pages.
  static const _maxPullPages = 1000;

  /// Returns true when every page was applied.
  Future<bool> _pullAll({
    required _SyncPass pass,
    required String businessId,
    required String deviceId,
    required String appVersion,
  }) async {
    await _pullStockLevelsFromEpoch(
      pass: pass,
      businessId: businessId,
      deviceId: deviceId,
      appVersion: appVersion,
    );
    return _pullPages(
      pass: pass,
      businessId: businessId,
      deviceId: deviceId,
      appVersion: appVersion,
      cursor: _metadata.pullCursorFor(businessId) ?? epochSyncCursor(),
      entityTypes: _pullEntityTypes,
      onCursor: (next) => _metadata.setPullCursorFor(businessId, next),
    );
  }

  Future<bool> _pullPages({
    required _SyncPass pass,
    required String businessId,
    required String deviceId,
    required String appVersion,
    required String cursor,
    required String entityTypes,
    Future<void> Function(String next)? onCursor,
  }) async {
    var position = cursor;
    for (var page = 0; page < _maxPullPages; page++) {
      if (pass.isStale) return false;

      final response = await _api.pull(
        deviceId: deviceId,
        appVersion: appVersion,
        cursor: position,
        limit: _pullPageLimit,
        entityTypes: entityTypes,
      );

      if (pass.isStale) return false;

      final changes = _asList(response['changes']);
      await _applyPullPage(
        pass: pass,
        changes: changes,
        businessId: businessId,
      );

      final next = response['next_cursor']?.toString();
      final advanced = next != null && next.isNotEmpty && next != position;
      if (advanced) {
        position = next;
        await onCursor?.call(next);
      }

      if (response['has_more'] != true || changes.isEmpty) return true;
      if (!advanced) return false;
    }
    return false;
  }

  /// Applies one page in a single transaction, so screens rebuild once per
  /// page rather than once per row.
  Future<void> _applyPullPage({
    required _SyncPass pass,
    required List<Map<String, dynamic>> changes,
    required String businessId,
  }) async {
    if (changes.isEmpty) return;

    Future<void> apply() async {
      final protected = await _protectedRecords(businessId);
      var queue = changes;
      // A second round for rows that needed a later row of the same page.
      for (var round = 0; round < 2 && queue.isNotEmpty; round++) {
        final failed = <Map<String, dynamic>>[];
        for (final change in queue) {
          try {
            await _applyPullChange(pass, businessId, change, protected);
          } on Object catch (error) {
            failed.add(change);
            if (round == 1) {
              // Skip it: one bad row must not stop all later downloads.
              pass.failures += 1;
              _warn(
                'could not apply ${change['entity_type']} '
                '${change['entity_id']}: $error',
              );
            }
          }
        }
        queue = failed;
      }
    }

    final database = _database;
    if (database == null) {
      await apply();
    } else {
      await database.transaction(apply);
    }
  }

  /// Records with unsent local changes. Overwriting them with the server copy
  /// would show the user's own edit being undone.
  Future<Set<String>> _protectedRecords(String businessId) async {
    final protected = <String>{};
    for (final job in await _queue.listUnresolved(businessId: businessId)) {
      final entityId = job.entityId;
      if (entityId == null) continue;
      protected.add('${job.entityType}:$entityId');
    }
    return protected;
  }

  Future<void> _applyPullChange(
    _SyncPass pass,
    String businessId,
    Map<String, dynamic> change,
    Set<String> protected,
  ) async {
    final entityType = change['entity_type']?.toString();
    final entityId = change['entity_id']?.toString();
    if (entityType == null || entityId == null) return;
    final key = '$entityType:$entityId';
    if (protected.contains(key)) return;

    final payload = change['payload'];
    final payloadMap = payload is Map
        ? Map<String, dynamic>.from(payload)
        : null;
    // Lines of a document that is still waiting to be finalized stay local.
    for (final parent in const {
      'sales_document_id': 'sales_documents',
      'purchase_document_id': 'purchase_documents',
    }.entries) {
      final parentId = payloadMap?[parent.key]?.toString();
      if (parentId != null && protected.contains('${parent.value}:$parentId')) {
        return;
      }
    }

    final syncVersion = _readInt(change['sync_version']) ?? 1;
    final updatedAt = _readDate(change['updated_at']);
    final isDeleted = change['is_deleted'] == true;

    final isEcho = _awaitingEcho[key] == syncVersion;
    final recentKey = '$businessId:$key';
    final recent = _recentlyApplied[recentKey];
    if (!isEcho &&
        recent != null &&
        recent.version == syncVersion &&
        DateTime.now().difference(recent.at) < _redeliveryMemory) {
      return;
    }
    if (isEcho) {
      // Take the server's normalised values, but never let our own echo blank
      // a field the server did not store.
      payloadMap?.removeWhere((_, value) => value == null);
      await _applyAck(
        entityType: entityType,
        entityId: entityId,
        syncVersion: syncVersion - 1,
        updatedAt: updatedAt,
        deviceId: change['device_id']?.toString(),
      );
    }

    final before = await _totalChanges();
    await _applyChange(
      entityType: entityType,
      businessId: businessId,
      entityId: entityId,
      syncVersion: syncVersion,
      updatedAt: updatedAt,
      isDeleted: isDeleted,
      deletedAt: DateTime.tryParse(
        change['deleted_at']?.toString() ?? '',
      )?.toUtc(),
      deviceId: change['device_id']?.toString(),
      payload: payloadMap,
    );
    _rememberApplied(recentKey, syncVersion);
    if (isEcho) {
      _awaitingEcho.remove(key);
      return;
    }
    // Count only rows that really changed: re-delivered rows must not make
    // the screens reload.
    final wrote = before == null
        ? !isDeleted
        : (await _totalChanges())! > before;
    if (wrote) {
      pass.downloaded += 1;
      pass.changed.add(entityType);
    }
  }

  void _rememberApplied(String key, int version) {
    final now = DateTime.now();
    if (_recentlyApplied.length >= 5000) {
      _recentlyApplied.removeWhere(
        (_, entry) => now.difference(entry.at) >= _redeliveryMemory,
      );
    }
    _recentlyApplied[key] = (version: version, at: now);
  }

  Future<int?> _totalChanges() async {
    final database = _database;
    if (database == null) return null;
    final row = await database
        .customSelect('SELECT total_changes() AS n')
        .getSingle();
    return row.read<int>('n');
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

  SyncState _withPassData(SyncState state, _SyncPass pass) {
    if (pass.changed.isEmpty) {
      return state.copyWith(lastDownloadedCount: pass.downloaded);
    }
    return state.copyWith(
      lastDownloadedCount: pass.downloaded,
      dataRevision: state.dataRevision + 1,
      changedEntities: Set.unmodifiable(pass.changed),
    );
  }

  Future<({int pending, int attention})> _queueCounts(String businessId) async {
    try {
      final jobs = await _queue.listUnresolved(businessId: businessId);
      final attention = jobs.where((job) => job.needsAttention).length;
      return (pending: jobs.length - attention, attention: attention);
    } on Object {
      return (pending: 0, attention: 0);
    }
  }

  /// Interrupted by the network, backgrounding or a business switch: not an
  /// error, the next pass continues.
  Future<SyncResult> _finishDeferred(
    SyncStateEmitter emit,
    _SyncPass pass,
    String businessId,
  ) async {
    const message = 'Sync interrupted — will retry shortly';
    await _queue.resetRunningToPending(businessId: businessId);
    final counts = await _queueCounts(businessId);
    try {
      LoggingService.instance.info('SyncCoordinator: $message');
    } on Object {
      // Logging may be unavailable in unit tests without dotenv.
    }
    emit(
      (s) => _withPassData(s, pass).copyWith(
        lifecycle: SyncLifecycleState.idle,
        lastResultMessage: message,
        pendingJobs: counts.pending,
        attentionCount: counts.attention,
        clearError: true,
        clearRunningJob: true,
      ),
    );
    return SyncResult(
      success: true,
      completedAt: DateTime.now().toUtc(),
      message: message,
      acceptedCount: pass.uploaded,
      downloadedCount: pass.downloaded,
    );
  }

  Future<SyncResult> _finishError(
    SyncStateEmitter emit,
    _SyncPass pass,
    String businessId,
    Object error,
    String context,
  ) async {
    await _queue.resetRunningToPending(businessId: businessId);
    _statusCache.remove(businessId);
    final counts = await _queueCounts(businessId);
    emit(
      (s) => _withPassData(s, pass).copyWith(
        pendingJobs: counts.pending,
        attentionCount: counts.attention,
      ),
    );
    return _finishFailure(emit: emit, error: error, context: context);
  }

  static bool _isDeviceNotRegistered(Object error) {
    if (error is! DioException) return false;
    final data = error.response?.data;
    if (data is Map && data['error'] is Map) {
      return (data['error'] as Map)['code'] == 'DEVICE_NOT_REGISTERED';
    }
    return false;
  }

  Future<SyncResult> _finishFailure({
    required SyncStateEmitter emit,
    required Object error,
    required String context,
  }) {
    if (_isDeviceNotRegistered(error)) {
      final businessId = _storage.read(StorageKeys.lastOpenedBusinessId);
      if (businessId != null && businessId.isNotEmpty) {
        unawaited(_metadata.clearDeviceRegistered(businessId));
      }
    }
    final auth = _isAuthFailure(error);
    // Server unreachable (no internet even though an adapter is up): that is
    // being offline, not a sync failure — the toolbar shows it as such.
    final lifecycle = auth
        ? SyncLifecycleState.needsAuthentication
        : isOfflineError(error)
        ? SyncLifecycleState.offline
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

  static DateTime _readDate(Object? value) =>
      DateTime.tryParse(value?.toString() ?? '')?.toUtc() ??
      DateTime.now().toUtc();

  static bool _looksLikeUuid(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$',
  ).hasMatch(value);

  static void _warn(String message) {
    try {
      LoggingService.instance.warn('SyncCoordinator: $message');
    } on Object {
      // Logging may be unavailable in unit tests without dotenv.
    }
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

  @visibleForTesting
  static bool isTransientSyncTransportErrorForTest(Object error) =>
      _isTransientSyncTransportError(error);

  static bool _isTransientSyncTransportError(Object error) {
    if (isOfflineError(error)) return true;
    if (error is DioException) {
      if (error.type == DioExceptionType.cancel) return true;
      final inner = error.error;
      if (inner is HttpException || inner is SocketException) return true;
    }
    final text = error.toString().toLowerCase();
    return text.contains('connection abort') ||
        text.contains('connection reset') ||
        text.contains('broken pipe');
  }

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
