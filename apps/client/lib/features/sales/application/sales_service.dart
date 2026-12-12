import 'dart:async';

import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/command_sync/application/command_sync_providers.dart';
import 'package:billing_baba/features/loyalty/models/loyalty_dto.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/data/party_payment_ledger_local_sync.dart';
import 'package:billing_baba/features/parties/data/pending_payment_outbox.dart';
import 'package:billing_baba/features/purchases/data/purchase_local_data_source.dart';
import 'package:billing_baba/features/documents/application/document_number_preview.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/application/sales_error_mapper.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:billing_baba/features/sales/data/sales_invoice_command_repository.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/data/sales_remote_data_source.dart';
import 'package:billing_baba/features/sales/data/sales_repository.dart';
import 'package:billing_baba/features/sales/data/sales_return_command_repository.dart';
import 'package:billing_baba/features/sales/data/sales_sync_status.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/models/mappers/sales_document_mapper.dart';
import 'package:billing_baba/features/sales/models/payment_in_model.dart';
import 'package:billing_baba/features/sales/models/requests/sales_requests.dart';
import 'package:billing_baba/features/sales/models/sale_document_model.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_model.dart';
import 'package:billing_baba/features/sales/models/sales_document_draft_input.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:billing_baba/features/export/utils/paginated_fetch.dart';
import 'package:billing_baba/features/sales/utils/sale_bill_tax.dart';
import 'package:billing_baba/shared/documents/document_line_id.dart';
import 'package:billing_baba/shared/documents/document_line_sync.dart';
import 'package:billing_baba/features/sales/utils/sale_line_tracking_codec.dart';
import 'package:billing_baba/shared/utils/date_time_utils.dart';
import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

export 'sales_error_mapper.dart' show SalesException, SalesOfflineException;

part 'sales_service.g.dart';

const _paymentUuid = Uuid();

typedef SalesSyncNowCallback = Future<void> Function();

class CreateAndFinalizeSaleResult {
  const CreateAndFinalizeSaleResult({
    required this.document,
    this.loyalty,
    this.earnedLoyaltyPoints = 0,
  });

  final SalesDocumentDto document;
  final SaleLoyaltyResultDto? loyalty;
  final int earnedLoyaltyPoints;
}

@Riverpod(keepAlive: true)
Future<SalesService> salesService(Ref ref) async {
  final api = await ref.watch(apiClientProvider.future);
  final partyService = await ref.watch(partyServiceProvider.future);
  final commandRepo = await ref.watch(
    salesInvoiceCommandRepositoryProvider.future,
  );
  final returnCommandRepo = await ref.watch(
    salesReturnCommandRepositoryProvider.future,
  );
  final transactionSettings = ref
      .watch(saleInvoiceSettingsProvider)
      .asData
      ?.value;
  final db = ref.watch(appDatabaseProvider);
  final salesLocal = SalesLocalDataSource(db);
  final pendingPayments = await ref.watch(pendingPaymentOutboxProvider.future);
  return SalesService(
    pendingPayments: pendingPayments,
    repository: SalesRepository(
      remote: SalesRemoteDataSource(api.dio),
      local: salesLocal,
    ),
    partyService: partyService,
    paymentLedgerSync: PartyPaymentLedgerLocalSync(
      salesLocal: salesLocal,
      purchaseLocal: PurchaseLocalDataSource(db),
    ),
    commandRepository: commandRepo,
    returnCommandRepository: returnCommandRepo,
    transactionSettingsLoader: () async =>
        ref.read(saleInvoiceSettingsProvider.future),
    initialTransactionSettings: transactionSettings,
    syncQueue: ref.watch(syncQueueProvider),
    syncNow: () async {
      final engine = await ref.read(commandAwareSyncEngineProvider.future);
      await engine.syncNow();
    },
  );
}

class SalesService {
  SalesService({
    required SalesRepository repository,
    required PartyService partyService,
    required PartyPaymentLedgerLocalSync paymentLedgerSync,
    SalesInvoiceCommandRepository? commandRepository,
    SalesReturnCommandRepository? returnCommandRepository,
    Future<SaleInvoiceSettings> Function()? transactionSettingsLoader,
    SaleInvoiceSettings? initialTransactionSettings,
    SyncQueue? syncQueue,
    SalesSyncNowCallback? syncNow,
    PendingPaymentOutbox? pendingPayments,
  }) : _pendingPayments = pendingPayments,
       _repository = repository,
       _partyService = partyService,
       _paymentLedgerSync = paymentLedgerSync,
       _commandRepository = commandRepository,
       _returnCommandRepository = returnCommandRepository,
       _transactionSettingsLoader = transactionSettingsLoader,
       _transactionSettings = initialTransactionSettings,
       _syncQueue = syncQueue,
       _syncNow = syncNow;

  final SalesRepository _repository;
  final PartyService _partyService;
  final PartyPaymentLedgerLocalSync _paymentLedgerSync;
  final SalesInvoiceCommandRepository? _commandRepository;
  final SalesReturnCommandRepository? _returnCommandRepository;
  final Future<SaleInvoiceSettings> Function()? _transactionSettingsLoader;
  SaleInvoiceSettings? _transactionSettings;
  final SyncQueue? _syncQueue;
  final SalesSyncNowCallback? _syncNow;
  final PendingPaymentOutbox? _pendingPayments;

  SalesRepository get repository => _repository;

  Future<Map<String, String>> _partyNameMap() async {
    final parties = await _partyService.fetchParties();
    return {for (final party in parties) party.id: party.name};
  }

  Future<SaleInvoiceSettings?> _transactionSettingsForDisplay() async {
    if (_transactionSettings != null) {
      return _transactionSettings;
    }
    final loader = _transactionSettingsLoader;
    if (loader == null) {
      return null;
    }
    try {
      _transactionSettings = await loader();
      return _transactionSettings;
    } on Object {
      return null;
    }
  }

  /// Shared party lookup for batched invoice page fetches.
  Future<Map<String, String>> fetchPartyNameMap() => _partyNameMap();

  Future<PaginatedSaleInvoices> fetchInvoicesPage(
    SalesDocumentListQuery query, {
    Map<String, String>? partyNames,
    bool remoteOnly = false,
  }) async {
    final queryDocumentType = SalesDocumentType.fromApiValue(
      query.documentType ?? '',
    );
    final isSalesReturnQuery =
        query.documentType == SalesDocumentType.salesReturn.apiValue;
    final mergeLocalDocuments =
        queryDocumentType != null &&
        _usesLocalSalesDocumentCommands(queryDocumentType);

    var localDocs = const <SalesDocumentDto>[];
    if (!remoteOnly) {
      if (mergeLocalDocuments && _commandRepository != null) {
        try {
          localDocs = await _commandRepository.listByDocumentType(
            queryDocumentType,
          );
        } on Object {
          localDocs = const [];
        }
      } else if (isSalesReturnQuery && _returnCommandRepository != null) {
        try {
          localDocs = await _returnCommandRepository.listSalesReturns();
        } on Object {
          localDocs = const [];
        }
      }
    }

    try {
      final resolvedPartyNames = partyNames ?? await _partyNameMap();
      final transactionSettings = await _transactionSettingsForDisplay();
      final response = await _repository.listDocuments(query);
      final remoteDocs = response.documents;

      final mergedDocs =
          !remoteOnly &&
              (mergeLocalDocuments || isSalesReturnQuery) &&
              localDocs.isNotEmpty
          ? _mergeLocalSalesDocuments(remoteDocs, localDocs)
          : remoteDocs;

      final items =
          mergedDocs
              .map(
                (dto) => SalesDocumentMapper.toInvoiceModel(
                  dto,
                  partyName: dto.partyId != null
                      ? (resolvedPartyNames[dto.partyId] ?? '')
                      : '',
                  transactionSettings: transactionSettings,
                ),
              )
              .toList()
            ..sort((a, b) => b.date.compareTo(a.date));

      final total =
          !remoteOnly &&
              (mergeLocalDocuments || isSalesReturnQuery) &&
              localDocs.isNotEmpty
          ? items.length
          : response.meta.total;
      final totalPages = total == 0 ? 1 : (total / query.limit).ceil();
      final start = (query.page - 1) * query.limit;
      final pageItems = await _enrichInvoiceSyncState(
        items.skip(start).take(query.limit).toList(),
      );

      final summaryDto = response.summary;
      final summary = summaryDto == null
          ? null
          : SaleInvoiceSummaryData(
              totalSalesAmount: double.tryParse(summaryDto.totalAmount) ?? 0,
              receivedAmount: double.tryParse(summaryDto.receivedAmount) ?? 0,
              balanceAmount: double.tryParse(summaryDto.balanceAmount) ?? 0,
            );

      return PaginatedSaleInvoices(
        items: pageItems,
        currentPage: query.page,
        totalPages: totalPages,
        totalItems: total,
        summary: summary,
      );
    } on DioException catch (error) {
      if (!remoteOnly &&
          (mergeLocalDocuments || isSalesReturnQuery) &&
          localDocs.isNotEmpty) {
        final resolvedPartyNames = partyNames ?? await _partyNameMap();
        final transactionSettings = await _transactionSettingsForDisplay();
        final sortedDocs = [...localDocs]
          ..sort((a, b) {
            final aDate = DateTimeUtils.parseApiDateTime(a.documentDate);
            final bDate = DateTimeUtils.parseApiDateTime(b.documentDate);
            return bDate.compareTo(aDate);
          });
        final items = sortedDocs
            .map(
              (dto) => SalesDocumentMapper.toInvoiceModel(
                dto,
                partyName: dto.partyId != null
                    ? (resolvedPartyNames[dto.partyId] ?? '')
                    : '',
                transactionSettings: transactionSettings,
              ),
            )
            .toList();

        final total = items.length;
        final totalPages = total == 0 ? 1 : (total / query.limit).ceil();
        final start = (query.page - 1) * query.limit;
        final pageItems = await _enrichInvoiceSyncState(
          items.skip(start).take(query.limit).toList(),
        );

        return PaginatedSaleInvoices(
          items: pageItems,
          currentPage: query.page,
          totalPages: totalPages,
          totalItems: total,
        );
      }
      throw mapSalesError(error);
    }
  }

  List<SalesDocumentDto> _mergeLocalSalesDocuments(
    List<SalesDocumentDto> remote,
    List<SalesDocumentDto> local,
  ) {
    final merged = <String, SalesDocumentDto>{
      for (final doc in remote) doc.id: doc,
    };

    for (final localDoc in local) {
      final remoteDoc = merged[localDoc.id];
      if (remoteDoc == null ||
          localDoc.status == 'draft' ||
          (localDoc.documentNumber?.startsWith('LOCAL-') ?? false) ||
          _shouldPreferLocalDocument(localDoc, remoteDoc)) {
        merged[localDoc.id] = localDoc;
      }
    }

    return merged.values.toList();
  }

  bool _shouldPreferLocalDocument(
    SalesDocumentDto local,
    SalesDocumentDto remote,
  ) {
    if (local.status == 'finalized' && remote.status == 'draft') {
      return true;
    }

    final localUpdated = DateTime.tryParse(local.updatedAt);
    final remoteUpdated = DateTime.tryParse(remote.updatedAt);
    if (localUpdated != null && remoteUpdated != null) {
      return localUpdated.isAfter(remoteUpdated);
    }
    return false;
  }

  Future<List<SaleInvoiceModel>> _enrichInvoiceSyncState(
    List<SaleInvoiceModel> invoices,
  ) async {
    if (_syncQueue == null || invoices.isEmpty) {
      return invoices;
    }

    final enriched = <SaleInvoiceModel>[];
    for (final invoice in invoices) {
      final jobs = await _syncQueue.listJobsForEntity(invoice.id);
      enriched.add(
        invoice.copyWith(
          syncState: resolveSaleInvoiceSyncState(
            jobs: jobs,
            isDraft: invoice.isDraft,
            invoiceNo: invoice.invoiceNo,
          ),
        ),
      );
    }
    return enriched;
  }

  Future<List<SaleInvoiceModel>> fetchInvoices({
    SalesDocumentListQuery? query,
  }) async {
    final page = await fetchInvoicesPage(
      query ??
          const SalesDocumentListQuery(
            documentType: 'tax_invoice',
            limit: 100,
          ),
    );
    return page.items;
  }

  Future<List<SaleInvoiceModel>> fetchDocumentsByType(
    SalesDocumentType type, {
    int limit = 100,
  }) async {
    final page = await fetchInvoicesPage(
      SalesDocumentListQuery(documentType: type.apiValue, limit: limit),
    );
    return page.items;
  }

  Future<PaginatedPaymentIn> fetchPaymentsPage(
    PaymentListQuery query, {
    Map<String, String>? partyNames,
  }) async {
    try {
      final resolvedPartyNames = partyNames ?? await _partyNameMap();
      final response = await _repository.listPayments(query);
      await _mirrorPaymentsForPartyLedger(response.payments);
      var items = response.payments
          .map(
            (dto) => SalesDocumentMapper.toPaymentInModel(
              dto,
              partyName: resolvedPartyNames[dto.partyId] ?? '',
            ),
          )
          .toList();

      var localOnlyCount = 0;
      if (query.page == 1) {
        final localItems = await _localPaymentInModels(
          resolvedPartyNames,
          query,
        );
        final remoteIds = response.payments
            .map((payment) => payment.id)
            .toSet();
        localOnlyCount = localItems
            .where((item) => !remoteIds.contains(item.id))
            .length;
        items = _mergePaymentInRecords(remote: items, local: localItems);
      }

      final total = response.meta.total + localOnlyCount;
      final totalPages = total == 0 ? 1 : (total / query.limit).ceil();

      return PaginatedPaymentIn(
        items: items,
        currentPage: query.page,
        totalPages: totalPages,
        totalItems: total,
      );
    } on DioException catch (error) {
      final resolvedPartyNames = partyNames ?? await _partyNameMap();
      if (!ApiErrorParser.isOffline(error)) {
        throw mapSalesError(error);
      }

      final localItems = await _localPaymentInModels(resolvedPartyNames, query);
      return PaginatedPaymentIn(
        items: localItems,
        currentPage: 1,
        totalPages: 1,
        totalItems: localItems.length,
      );
    }
  }

  Future<List<PaymentInModel>> _localPaymentInModels(
    Map<String, String> partyNames,
    PaymentListQuery query,
  ) async {
    final businessId = _partyService.activeBusinessId;
    final local = _repository.local;
    if (businessId == null || local == null) return const [];

    final docs = await local.listByType(
      businessId: businessId,
      documentType: PartyPaymentLedgerLocalSync.paymentInDocumentType,
    );

    return docs
        .where((doc) {
          if (query.partyId != null && doc.partyId != query.partyId) {
            return false;
          }
          return true;
        })
        .map(
          (doc) => SalesDocumentMapper.paymentInFromLocalDocument(
            doc,
            partyName: partyNames[doc.partyId ?? ''] ?? '',
          ),
        )
        .toList();
  }

  List<PaymentInModel> _mergePaymentInRecords({
    required List<PaymentInModel> remote,
    required List<PaymentInModel> local,
  }) {
    final byId = {for (final item in remote) item.id: item};
    for (final item in local) {
      byId.putIfAbsent(item.id, () => item);
    }
    return byId.values.toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  Future<List<PaymentInModel>> fetchPayments({
    PaymentListQuery? query,
  }) async {
    final page = await fetchPaymentsPage(
      query ?? const PaymentListQuery(direction: 'received', limit: 100),
    );
    return page.items;
  }

  Future<AddSaleFormState> loadSaleForm(String documentId) async {
    SalesDocumentDto? document;
    if (_commandRepository != null) {
      document = await _commandRepository.getDocument(documentId);
    }

    if (document == null) {
      try {
        document = await _repository.getDocument(documentId);
      } on DioException catch (error) {
        throw mapSalesError(error);
      }
    }

    final partyNames = await _partyNameMap();
    final partyName = document.partyId != null
        ? (partyNames[document.partyId] ?? '')
        : '';

    final date = DateTimeUtils.parseApiDateTime(document.documentDate);
    final items = _linesToSaleLineItems(document.lines);

    return AddSaleFormState(
      documentId: document.id,
      partyId: document.partyId,
      billingName: partyName,
      invoiceNumber: document.documentNumber ?? 'Draft',
      invoiceNumberMode: document.documentNumber == null
          ? InvoiceNumberMode.auto
          : InvoiceNumberMode.manual,
      invoiceDate: DateTime(date.year, date.month, date.day),
      invoiceTime: TimeOfDay.fromDateTime(date),
      description: document.notes ?? '',
      items: items,
    );
  }

  bool _usesLocalSalesDocumentCommands(SalesDocumentType type) =>
      switch (type) {
        SalesDocumentType.taxInvoice ||
        SalesDocumentType.billOfSupply ||
        SalesDocumentType.estimate ||
        SalesDocumentType.saleOrder ||
        SalesDocumentType.deliveryChallan ||
        SalesDocumentType.normalInvoice => true,
        SalesDocumentType.pos || SalesDocumentType.salesReturn => false,
      };

  Future<SalesDocumentDto> saveDocumentDraft(
    SalesDocumentDraftInput input, {
    required Map<String, String> itemNameToId,
  }) async {
    if (_usesLocalSalesDocumentCommands(input.documentType) &&
        _commandRepository != null) {
      return _commandRepository.saveDraft(input, itemNameToId: itemNameToId);
    }

    if (input.documentType == SalesDocumentType.salesReturn &&
        _returnCommandRepository != null) {
      return _returnCommandRepository.saveDraft(
        input,
        itemNameToId: itemNameToId,
      );
    }

    try {
      final document = input.documentId == null
          ? await _repository.createDocument(
              CreateSalesDocumentRequest(
                documentType: input.documentType.apiValue,
                documentSeries: input.documentSeries,
                partyId: input.partyId,
                isGstFormal: input.isGstFormal,
                documentDate: _apiDocumentDate(input),
                convertedFromId: input.convertedFromId,
                notes: input.notes?.trim().isEmpty ?? true ? null : input.notes,
              ),
            )
          : await _syncGenericDocumentHeader(input);

      await _syncLinesGeneric(
        documentId: document.id,
        items: input.items,
        itemNameToId: itemNameToId,
        existingLines: document.lines,
        taxOption: input.taxOption,
        isInterState: input.isInterState,
      );

      return _repository.getDocument(document.id);
    } on DioException catch (error) {
      throw mapSalesError(error);
    }
  }

  Future<SalesDocumentDto> saveDraft(
    AddSaleFormState form, {
    required Map<String, String> itemNameToId,
    bool isGstFormal = true,
    bool calculateTaxBasedOnMrp = false,
    bool isInterState = false,
  }) {
    return saveDocumentDraft(
      SalesDocumentDraftInput(
        documentId: form.documentId,
        partyId: form.partyId,
        documentType: SalesDocumentType.taxInvoice,
        documentSeries: SalesConstants.defaultDocumentSeries,
        documentDate: form.invoiceDate,
        documentTime: form.invoiceTime,
        notes: form.description,
        godownId: form.godownId,
        isGstFormal: isGstFormal,
        convertedFromId: form.attachedSaleOrderIds.isNotEmpty
            ? form.attachedSaleOrderIds.first
            : null,
        items: form.items,
        taxOption: form.taxOption,
        requestedDocumentNumber: _requestedSaleDocumentNumber(form),
        calculateTaxBasedOnMrp: calculateTaxBasedOnMrp,
        isInterState: isInterState,
      ),
      itemNameToId: itemNameToId,
    );
  }

  String? _requestedSaleDocumentNumber(AddSaleFormState form) {
    if (form.invoiceNumberMode != InvoiceNumberMode.manual) return null;
    final number = form.invoiceNumber.trim();
    if (number.isEmpty || number == 'Auto') return null;
    return number;
  }

  Future<SalesDocumentDto> finalizeDocumentDraft(
    SalesDocumentDraftInput input, {
    required Map<String, String> itemNameToId,
    String? godownId,
    FinalizeSalePaymentCommand? payment,
    List<FinalizeSalePaymentCommand>? payments,
  }) async {
    if (input.partyId == null || input.partyId!.isEmpty) {
      throw const SalesException('Party is required');
    }

    if (_usesLocalSalesDocumentCommands(input.documentType) &&
        _commandRepository != null) {
      final draft = await _commandRepository.saveDraft(
        input,
        itemNameToId: itemNameToId,
      );
      await _commandRepository.finalize(
        documentId: draft.id,
        localDocumentNumber: draft.documentNumber,
        godownId: godownId ?? input.godownId,
        payments: payments != null && payments.length > 1 ? payments : null,
        payment: payments != null && payments.length > 1
            ? null
            : (payment ?? payments?.firstOrNull),
      );
      return (await _commandRepository.getDocument(draft.id)) ?? draft;
    }

    if (input.documentType == SalesDocumentType.salesReturn &&
        _returnCommandRepository != null) {
      final draft = await _returnCommandRepository.saveDraft(
        input,
        itemNameToId: itemNameToId,
      );
      await _returnCommandRepository.finalize(
        documentId: draft.id,
        localDocumentNumber: draft.documentNumber,
        godownId: godownId ?? input.godownId,
        payment: payment,
      );
      return (await _returnCommandRepository.getDocument(draft.id)) ?? draft;
    }

    final draft = await saveDocumentDraft(input, itemNameToId: itemNameToId);
    await _repository.finalizeDocument(
      draft.id,
      godownId: godownId ?? input.godownId,
    );
    return _repository.getDocument(draft.id);
  }

  Future<SaleDocumentFormState> loadSaleDocumentForm(String documentId) async {
    SalesDocumentDto? document;
    if (_returnCommandRepository != null) {
      document = await _returnCommandRepository.getDocument(documentId);
    }
    if (document == null && _commandRepository != null) {
      document = await _commandRepository.getDocument(documentId);
    }

    if (document == null) {
      try {
        document = await _repository.getDocument(documentId);
      } on DioException catch (error) {
        throw mapSalesError(error);
      }
    }

    final partyNames = await _partyNameMap();
    final partyName = document.partyId != null
        ? (partyNames[document.partyId] ?? '')
        : '';

    final date = DateTimeUtils.parseApiDateTime(document.documentDate);
    final items = _linesToSaleLineItems(document.lines);
    final transactionSettings = await _transactionSettingsForDisplay();

    return SaleDocumentFormState(
      isFormOpen: true,
      documentId: document.id,
      partyId: document.partyId,
      party: partyName,
      refNo: formatStoredDocumentNumberForDisplay(
        documentNumber: document.documentNumber,
        documentSeries: document.documentSeries,
        settings: transactionSettings,
        fallback: '',
      ),
      invoiceDate: DateTime(date.year, date.month, date.day),
      invoiceTime: TimeOfDay.fromDateTime(date),
      description: document.notes ?? '',
      items: items,
    );
  }

  List<SaleLineItem> _linesToSaleLineItems(List<SalesDocumentLineDto> lines) {
    if (lines.isEmpty) {
      return [SaleLineItem.empty(id: newDocumentLineId())];
    }

    return lines.map((line) {
      final qty = double.tryParse(line.quantity) ?? 0;
      final price = double.tryParse(line.unitPrice) ?? 0;
      final discountAmount = double.tryParse(line.discountAmount) ?? 0;
      final lineSubtotal = qty * price;
      final discountPercent = lineSubtotal > 0
          ? (discountAmount / lineSubtotal) * 100
          : 0.0;
      final taxPercent = double.tryParse(line.taxRate) ?? 0;

      return SaleLineTrackingCodec.applyFromLineDto(
        SaleLineItem(
          id: line.id,
          serverLineId: line.id,
          itemId: line.itemId,
          qty: qty,
          unit: line.unit,
          pricePerUnit: price,
          discountPercent: discountPercent,
          taxPercent: taxPercent,
        ),
        line,
      );
    }).toList();
  }

  Future<SalesDocumentDto> _syncGenericDocumentHeader(
    SalesDocumentDraftInput input,
  ) async {
    await _repository.updateDocument(
      input.documentId!,
      UpdateSalesDocumentRequest(
        partyId: input.partyId,
        documentDate: _apiDocumentDate(input),
        notes: input.notes?.trim().isEmpty ?? true ? null : input.notes,
      ),
    );
    return _repository.getDocument(input.documentId!);
  }

  Future<void> _syncLinesGeneric({
    required String documentId,
    required List<SaleLineItem> items,
    required Map<String, String> itemNameToId,
    required List<SalesDocumentLineDto> existingLines,
    String taxOption = 'NONE',
    bool isInterState = false,
  }) async {
    final existingIds = existingLines.map((line) => line.id).toSet();
    final keptServerIds = <String>{};

    for (var i = 0; i < items.length; i++) {
      final line = items[i];
      if (line.qty <= 0 && line.itemName.trim().isEmpty) continue;

      final itemId = line.itemId ?? itemNameToId[line.itemName.trim()];
      if (itemId == null && line.itemName.trim().isNotEmpty) {
        throw SalesException('Item not found: ${line.itemName}');
      }
      if (itemId == null) continue;

      // Sanitize unit: backend requires min(1) max(50), rejects 'NONE'/empty.
      final rawUnit = line.unit.trim();
      final sanitizedUnit = (rawUnit.isEmpty || rawUnit.toUpperCase() == 'NONE')
          ? 'Pcs'
          : rawUnit;

      final taxPercent = effectiveSaleLineTaxPercent(
        taxOption: taxOption,
        lineTaxPercent: line.taxPercent,
      );

      final tracking = SaleLineTrackingCodec.localStorageFields(line);

      final request = CreateSalesLineRequest(
        itemId: itemId,
        quantity: line.qty.toStringAsFixed(4),
        unit: sanitizedUnit,
        unitPrice: line.pricePerUnit.toStringAsFixed(4),
        discountAmount:
            (line.qty * line.pricePerUnit * (line.discountPercent / 100))
                .toStringAsFixed(4),
        taxRate: taxPercent.toStringAsFixed(4),
        taxType: taxPercent <= 0
            ? 'none'
            : (isInterState ? 'igst' : 'cgst_sgst'),
        sortOrder: i,
        serialNo: tracking.serialNo,
        batchNo: tracking.batchNo,
        modelNo: tracking.modelNo,
        expDate: tracking.expDate,
        mfgDate: tracking.mfgDate,
        size: tracking.size,
      );

      final serverLineId = resolveSaleServerLineId(
        localServerLineId: line.serverLineId,
        sortOrder: i,
        itemId: itemId,
        existingLines: existingLines,
        keptServerIds: keptServerIds,
      );

      if (serverLineId != null) {
        keptServerIds.add(serverLineId);
        await _repository.updateLine(
          documentId,
          serverLineId,
          UpdateSalesLineRequest(
            itemId: itemId,
            quantity: request.quantity,
            unit: sanitizedUnit,
            unitPrice: request.unitPrice,
            discountAmount: request.discountAmount,
            taxRate: request.taxRate,
            taxType: request.taxType,
            sortOrder: i,
            serialNo: tracking.serialNo,
            batchNo: tracking.batchNo,
            modelNo: tracking.modelNo,
            expDate: tracking.expDate,
            mfgDate: tracking.mfgDate,
            size: tracking.size,
          ),
        );
      } else {
        final created = await _repository.addLine(documentId, request);
        keptServerIds.add(created.id);
      }
    }

    for (final existingId in existingIds) {
      if (!keptServerIds.contains(existingId)) {
        await _repository.deleteLine(documentId, existingId);
      }
    }
  }

  Future<CreateAndFinalizeSaleResult> createAndFinalizeSale(
    AddSaleFormState form, {
    required String? partyId,
    required Map<String, String> itemNameToId,
    String? godownId,
    bool isGstFormal = true,
    double loyaltyPointsRedeemed = 0,
    String? shortPaymentHandling,
    double? shortfallAmount,
    bool isInterState = false,
  }) async {
    if (partyId == null || partyId.isEmpty) {
      throw const SalesException('Party is required');
    }

    final receivedAmount = form.saleType == SaleType.cash
        ? form.totalPaymentsAmount
        : (form.receivedEnabled ? form.receivedAmount : 0);

    if (_commandRepository != null) {
      final draft = await saveDraft(
        form.copyWith(partyId: partyId, godownId: godownId),
        itemNameToId: itemNameToId,
        isInterState: isInterState,
      );

      FinalizeSalePaymentCommand? payment;
      if (receivedAmount > 0) {
        payment = FinalizeSalePaymentCommand(
          amount: receivedAmount.toStringAsFixed(4),
          paymentMode: SalesPaymentModes.toApi(form.paymentType),
          bankAccountId: form.payments.isNotEmpty
              ? form.payments.first.bankAccountId
              : null,
          shortPaymentHandling: shortPaymentHandling,
          shortfallAmount: shortfallAmount != null && shortfallAmount > 0
              ? shortfallAmount.toStringAsFixed(4)
              : null,
        );
      }

      await _commandRepository.finalize(
        documentId: draft.id,
        localDocumentNumber: draft.documentNumber,
        godownId: godownId ?? form.godownId,
        payment: payment,
      );

      final finalized = await _commandRepository.getDocument(draft.id);
      return CreateAndFinalizeSaleResult(
        document: finalized ?? draft,
      );
    }

    try {
      final draft = await saveDraft(
        form.copyWith(partyId: partyId, godownId: godownId),
        itemNameToId: itemNameToId,
        isInterState: isInterState,
      );
      final finalizeResult = await _repository.finalizeDocument(
        draft.id,
        godownId: godownId ?? form.godownId,
        loyaltyPointsRedeemed: loyaltyPointsRedeemed,
      );
      final finalized = await _repository.getDocument(draft.id);

      final paymentEntries = form.payments
          .where((payment) => payment.amount > 0)
          .toList(growable: false);
      if (paymentEntries.isNotEmpty) {
        final routeToHiddenLedger =
            shortPaymentHandling == 'unrecovered' &&
            shortfallAmount != null &&
            shortfallAmount > 0;
        final payableTotal = form.invoiceTotal;
        final paymentDate = DateTimeUtils.toApiIso(
          DateTimeUtils.mergeDateAndTime(
            date: form.invoiceDate,
            time: form.invoiceTime,
          ),
        );

        for (var i = 0; i < paymentEntries.length; i++) {
          final entry = paymentEntries[i];
          final typeLabel = entry.type.trim().isEmpty ? 'Cash' : entry.type;
          final paymentMode = SalesPaymentModes.toApi(typeLabel);
          final isLast = i == paymentEntries.length - 1;
          final allocationAmount = routeToHiddenLedger && isLast
              ? payableTotal
              : entry.amount;

          await _repository.createPayment(
            CreatePaymentRequest(
              partyId: partyId,
              direction: 'received',
              amount: entry.amount.toStringAsFixed(4),
              paymentMode: paymentMode,
              source: 'document_finalize',
              paymentDate: paymentDate,
              shortPaymentHandling: isLast ? shortPaymentHandling : null,
              shortfallAmount:
                  isLast && shortfallAmount != null && shortfallAmount > 0
                  ? shortfallAmount.toStringAsFixed(4)
                  : null,
              allocations: [
                PaymentAllocationRequest(
                  salesDocumentId: finalized.id,
                  allocatedAmount: allocationAmount.toStringAsFixed(4),
                ),
              ],
              bankAccountId: entry.bankAccountId,
            ),
          );
        }
      } else if (receivedAmount > 0) {
        final paymentMode = SalesPaymentModes.toApi(form.paymentType);
        await _repository.createPayment(
          CreatePaymentRequest(
            partyId: partyId,
            direction: 'received',
            amount: receivedAmount.toStringAsFixed(4),
            paymentMode: paymentMode,
            bankAccountId: form.payments.isNotEmpty
                ? form.payments.first.bankAccountId
                : null,
            source: 'document_finalize',
            paymentDate: DateTimeUtils.toApiIso(
              DateTimeUtils.mergeDateAndTime(
                date: form.invoiceDate,
                time: form.invoiceTime,
              ),
            ),
            shortPaymentHandling: shortPaymentHandling,
            shortfallAmount: shortfallAmount != null && shortfallAmount > 0
                ? shortfallAmount.toStringAsFixed(4)
                : null,
            allocations: [
              PaymentAllocationRequest(
                salesDocumentId: finalized.id,
                allocatedAmount: receivedAmount.toStringAsFixed(4),
              ),
            ],
          ),
        );
      }

      return CreateAndFinalizeSaleResult(
        document: finalized,
        loyalty: finalizeResult.loyalty,
        earnedLoyaltyPoints: finalizeResult.loyalty?.earnedPointsInt ?? 0,
      );
    } on DioException catch (error) {
      throw mapSalesError(error);
    }
  }

  Future<void> deleteDraft(String documentId) async {
    // Credit notes live in their own local repository; without this they fell
    // through to the server and failed with "Sales document not found".
    if (_returnCommandRepository != null) {
      final localReturn = await _returnCommandRepository.getDocument(
        documentId,
      );
      if (localReturn != null) {
        await _returnCommandRepository.deleteDraft(documentId);
        return;
      }
    }

    if (_commandRepository != null) {
      final local = await _commandRepository.getDocument(documentId);
      if (local != null &&
          local.documentType == SalesDocumentType.taxInvoice.apiValue) {
        await _commandRepository.deleteDraft(documentId);
        return;
      }
    }

    try {
      await _repository.deleteDocument(documentId);
    } on DioException catch (error) {
      throw mapSalesError(error);
    }
  }

  Future<void> cancelSale(String documentId) async {
    try {
      await _repository.cancelDocument(documentId);
    } on DioException catch (error) {
      throw mapSalesError(error);
    }
  }

  Future<SalesDocumentDto> convertDocument(
    String documentId, {
    required String targetType,
    bool applyGst = false,
  }) async {
    try {
      return await _repository.convertDocument(
        documentId,
        ConvertSalesDocumentRequest(
          targetType: targetType,
          applyGst: applyGst,
        ),
      );
    } on DioException catch (error) {
      throw mapSalesError(error);
    }
  }

  Future<SalesDocumentDto> fetchDocument(String documentId) async {
    try {
      return await _repository.getDocument(documentId);
    } on DioException catch (error) {
      throw mapSalesError(error);
    }
  }

  /// Resolves a document from command-sync local stores first, then the API.
  Future<SalesDocumentDto> getSalesDocument(String documentId) async {
    SalesDocumentDto? document;
    final returnRepo = _returnCommandRepository;
    if (returnRepo != null) {
      document = await returnRepo.getDocument(documentId);
    }
    final commandRepo = _commandRepository;
    if (document == null && commandRepo != null) {
      document = await commandRepo.getDocument(documentId);
    }
    if (document == null) {
      return fetchDocument(documentId);
    }
    return document;
  }

  /// Updates line quantities on a draft sale by inventory item id.
  Future<SalesDocumentDto> applyLineQuantitiesByItemId(
    SalesDocumentDto document,
    Map<String, double> qtyByItemId,
  ) async {
    try {
      for (final line in document.lines) {
        final targetQty = qtyByItemId[line.itemId];
        if (targetQty == null) continue;
        final currentQty = double.tryParse(line.quantity) ?? 0;
        if (targetQty == currentQty) continue;
        if (targetQty <= 0) {
          await _repository.deleteLine(document.id, line.id);
          continue;
        }
        await _repository.updateLine(
          document.id,
          line.id,
          UpdateSalesLineRequest(quantity: targetQty.toString()),
        );
      }
      return await _repository.getDocument(document.id);
    } on DioException catch (error) {
      throw mapSalesError(error);
    }
  }

  Future<SalesDocumentDto> finalizeDraft(
    String documentId, {
    String? godownId,
  }) async {
    if (_commandRepository != null) {
      final local = await _commandRepository.getDocument(documentId);
      if (local != null &&
          local.documentType == SalesDocumentType.taxInvoice.apiValue &&
          local.status == 'draft') {
        await _commandRepository.finalize(
          documentId: documentId,
          localDocumentNumber: local.documentNumber,
          godownId: godownId,
        );
        final finalized = await _commandRepository.getDocument(documentId);
        return finalized ?? local;
      }
    }

    try {
      await _repository.finalizeDocument(documentId, godownId: godownId);
      return _repository.getDocument(documentId);
    } on DioException catch (error) {
      throw mapSalesError(error);
    }
  }

  Future<PaymentInModel> createPayment(CreatePaymentRequest request) async {
    final partyNames = await _partyNameMap();
    final localId = request.id ?? _paymentUuid.v4();
    // The server stores the payment under this id, so the local ledger copy
    // and the server row share one id and a retried create is a no-op.
    final idRequest = request.withId(localId);
    final localPayment = _buildLocalPaymentDto(idRequest, paymentId: localId);

    await _mirrorPaymentsForPartyLedger([localPayment]);

    try {
      final payment = await _repository.createPayment(idRequest);
      await _adoptServerPayment(localId, idRequest.direction, payment);
      return SalesDocumentMapper.toPaymentInModel(
        payment,
        partyName: partyNames[payment.partyId] ?? '',
      );
    } on DioException catch (error) {
      if (!_shouldKeepLocalPayment(error)) {
        await _paymentLedgerSync.softDeletePayment(
          paymentId: localId,
          direction: idRequest.direction,
        );
        throw mapSalesError(error);
      }

      // Saved on this device only: queue it durably until the server confirms.
      final businessId = _partyService.activeBusinessId;
      final outbox = _pendingPayments;
      if (businessId != null && outbox != null) {
        await outbox.add(businessId, idRequest);
      }
      unawaited(flushPendingPayments(syncFirst: true));
      return SalesDocumentMapper.toPaymentInModel(
        localPayment,
        partyName: partyNames[idRequest.partyId] ?? '',
      );
    }
  }

  /// Replaces the local copy with the server's version of the payment.
  /// Servers older than client-id support assign their own id; drop the
  /// local copy in that case so the ledger does not show it twice.
  Future<void> _adoptServerPayment(
    String localId,
    String direction,
    PaymentDto payment,
  ) async {
    if (payment.id != localId) {
      await _paymentLedgerSync.softDeletePayment(
        paymentId: localId,
        direction: direction,
      );
    }
    await _mirrorPaymentsForPartyLedger([payment]);
  }

  PaymentDto _buildLocalPaymentDto(
    CreatePaymentRequest request, {
    required String paymentId,
  }) {
    final now = DateTime.now().toUtc().toIso8601String();
    final paymentDate = request.paymentDate ?? now;
    return PaymentDto(
      id: paymentId,
      partyId: request.partyId,
      direction: request.direction,
      amount: request.amount,
      discountAmount: request.discountAmount ?? '0',
      paymentMode: request.paymentMode,
      paymentDate: paymentDate,
      referenceNumber: request.referenceNumber,
      notes: request.notes,
      shortPaymentHandling: request.shortPaymentHandling,
      createdAt: now,
      updatedAt: now,
      allocations: [
        for (final allocation in request.allocations)
          PaymentAllocationDto(
            id: _paymentUuid.v4(),
            paymentId: paymentId,
            salesDocumentId: allocation.salesDocumentId,
            purchaseDocumentId: allocation.purchaseDocumentId,
            allocatedAmount: allocation.allocatedAmount,
          ),
      ],
    );
  }

  bool _shouldKeepLocalPayment(DioException error) {
    if (ApiErrorParser.isOffline(error)) return true;
    final code = ApiErrorParser.errorCode(error);
    if (code == 'NOT_FOUND') return true;
    return false;
  }

  Future<void>? _flushInFlight;

  /// A party/invoice still missing after this many pushes is gone for good.
  static const _maxPendingNotFoundAttempts = 20;

  /// Sends every payment still waiting in the outbox. Safe to call often:
  /// concurrent calls share one run, and each create is idempotent on the
  /// server (client id), so a lost response never produces a duplicate.
  Future<void> flushPendingPayments({bool syncFirst = false}) {
    return _flushInFlight ??= _flushPendingPayments(
      syncFirst: syncFirst,
    ).whenComplete(() => _flushInFlight = null);
  }

  Future<void> _flushPendingPayments({required bool syncFirst}) async {
    final businessId = _partyService.activeBusinessId;
    final outbox = _pendingPayments;
    if (businessId == null || outbox == null) return;
    final pending = outbox.list(businessId);
    if (pending.isEmpty) return;

    // The payment may reference a party or invoice that is itself still
    // waiting to sync; push those first.
    final sync = _syncNow;
    if (syncFirst && sync != null) {
      try {
        await sync();
      } on Object {
        // Best-effort — the create below reports what is still missing.
      }
    }

    for (final entry in pending) {
      try {
        final payment = await _repository.createPayment(entry.request);
        await _adoptServerPayment(
          entry.id,
          entry.request.direction,
          payment,
        );
        await outbox.remove(businessId, entry.id);
      } on DioException catch (error) {
        final missingTooLong =
            ApiErrorParser.errorCode(error) == 'NOT_FOUND' &&
            entry.attempts >= _maxPendingNotFoundAttempts;
        if (_isRetryablePaymentPushError(error) && !missingTooLong) {
          await outbox.replace(
            businessId,
            entry.failedAttempt(ApiErrorParser.errorCode(error) ?? 'offline'),
          );
          // Offline: the rest will fail the same way.
          if (ApiErrorParser.isOffline(error)) return;
          continue;
        }
        // The server refused it for good (validation error, or the payment
        // was deleted). Keeping the copy would leave a ledger row that can
        // never be saved, opened or deleted.
        debugPrint(
          '[SalesService] pending payment ${entry.id} rejected '
          '(${ApiErrorParser.errorCode(error)}); removing local copy',
        );
        await _paymentLedgerSync.softDeletePayment(
          paymentId: entry.id,
          direction: entry.request.direction,
        );
        await outbox.remove(businessId, entry.id);
      }
    }
  }

  bool _isRetryablePaymentPushError(DioException error) {
    if (ApiErrorParser.isOffline(error)) return true;
    final status = error.response?.statusCode;
    if (status == null) return true;
    if (status >= 500) return true;
    if (status == 401 || status == 403 || status == 408 || status == 429) {
      return true;
    }
    // Party or invoice not on the server yet — it may still be syncing.
    return ApiErrorParser.errorCode(error) == 'NOT_FOUND';
  }

  /// Deletes a payment on the server and removes its local party-ledger
  /// mirror. [direction] is `received` (payment in) or `paid` (payment out).
  ///
  /// A server 404 means the payment no longer exists there (deleted on
  /// another device, or an offline-created local mirror whose push never
  /// landed). The local mirror is then orphaned, so it is removed and the
  /// delete counts as done instead of failing with "Payment not found".
  Future<void> deletePayment(
    String paymentId, {
    String direction = 'received',
  }) async {
    // A payment still waiting to upload must not be sent after its delete.
    final businessId = _partyService.activeBusinessId;
    if (businessId != null) {
      await _pendingPayments?.remove(businessId, paymentId);
    }
    try {
      await _repository.deletePayment(paymentId);
    } on DioException catch (error) {
      if (ApiErrorParser.errorCode(error) != 'NOT_FOUND') {
        throw mapSalesError(error);
      }
      debugPrint(
        '[SalesService] payment $paymentId not on server; '
        'removing orphaned local ledger mirror',
      );
    }
    await _paymentLedgerSync.softDeletePayment(
      paymentId: paymentId,
      direction: direction,
    );
  }

  Future<PaymentInModel> getPayment(String paymentId) async {
    try {
      final partyNames = await _partyNameMap();
      final payment = await _repository.getPayment(paymentId);
      return SalesDocumentMapper.toPaymentInModel(
        payment,
        partyName: partyNames[payment.partyId] ?? '',
      );
    } on DioException catch (error) {
      throw mapSalesError(error);
    }
  }

  Future<PaymentInModel> updatePaymentMetadata(
    String paymentId,
    UpdatePaymentRequest request,
  ) async {
    try {
      final partyNames = await _partyNameMap();
      final payment = await _repository.updatePayment(paymentId, request);
      await _mirrorPaymentsForPartyLedger([payment]);
      return SalesDocumentMapper.toPaymentInModel(
        payment,
        partyName: partyNames[payment.partyId] ?? '',
      );
    } on DioException catch (error) {
      throw mapSalesError(error);
    }
  }

  /// Replaces an unallocated payment by voiding the old row and creating a new one.
  Future<PaymentInModel> replacePayment(
    String paymentId,
    CreatePaymentRequest request,
  ) async {
    await deletePayment(paymentId);
    return createPayment(request);
  }

  /// Backfills local Drift rows used by party outstanding projection.
  ///
  /// Returns false when the list request fails. Nothing is written in that
  /// case, so a partial page cannot replace the last complete mirror.
  ///
  /// Also pushes payments still waiting in the outbox, then removes ledger
  /// copies of payments the server no longer has (deleted on another device,
  /// or rejected) so the party ledger cannot show rows that fail to open.
  Future<bool> syncReceivedPaymentsForPartyLedger() async {
    try {
      await flushPendingPayments();
    } on Object catch (error) {
      debugPrint('[SalesService] pending payment flush failed: $error');
    }
    try {
      final listedAt = DateTime.now().toUtc();
      var serverTotal = 0;
      final collected = await PaginatedFetch.fetchAll<PaymentDto>(
        fetchPage: (page) async {
          final response = await _repository.listPayments(
            PaymentListQuery(
              page: page,
              limit: PaginatedFetch.defaultPageSize,
              direction: 'received',
            ),
          );
          serverTotal = response.meta.total;
          final totalPages = response.meta.total == 0
              ? 1
              : (response.meta.total / PaginatedFetch.defaultPageSize).ceil();
          return (items: response.payments, totalPages: totalPages);
        },
      );
      await _mirrorPaymentsForPartyLedger(collected);
      // Only prune against a complete list (fetchAll caps the page count).
      if (collected.length >= serverTotal) {
        await _removeStalePaymentMirrors(
          direction: 'received',
          serverPayments: collected,
          listedAt: listedAt,
        );
      }
      return true;
    } on DioException {
      return false;
    }
  }

  Future<void> _removeStalePaymentMirrors({
    required String direction,
    required List<PaymentDto> serverPayments,
    required DateTime listedAt,
  }) async {
    final businessId = _partyService.activeBusinessId;
    if (businessId == null) return;
    final removed = await _paymentLedgerSync.removeStaleMirrors(
      businessId: businessId,
      direction: direction,
      serverIds: {for (final payment in serverPayments) payment.id},
      pendingIds: _pendingPayments?.ids(businessId) ?? const {},
      listedAt: listedAt,
    );
    if (removed > 0) {
      debugPrint(
        '[SalesService] removed $removed stale $direction payment '
        'copies from the party ledger',
      );
    }
  }

  Future<void> _mirrorPaymentsForPartyLedger(List<PaymentDto> payments) async {
    final businessId = _partyService.activeBusinessId;
    if (businessId == null || payments.isEmpty) return;
    for (final payment in payments) {
      await _paymentLedgerSync.upsertFromPaymentDto(
        businessId: businessId,
        payment: payment,
      );
    }
  }

  Future<List<PaymentAllocationRequest>> buildFifoAllocations({
    required String partyId,
    required double amount,
    double hiddenLedgerShortfall = 0,
  }) async {
    if (amount <= 0) return const [];

    final invoices = await PaginatedFetch.fetchAll<SaleInvoiceModel>(
      fetchPage: (page) async {
        final pageResult = await fetchInvoicesPage(
          SalesDocumentListQuery(
            documentType: 'tax_invoice',
            status: 'finalized',
            partyId: partyId,
            page: page,
            limit: PaginatedFetch.defaultPageSize,
            order: 'asc',
          ),
        );
        return (items: pageResult.items, totalPages: pageResult.totalPages);
      },
    );

    final sorted =
        invoices
            .where(
              (invoice) =>
                  invoice.partyId == partyId &&
                  !invoice.isDraft &&
                  invoice.balance > 0,
            )
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));

    var remaining = amount;
    final allocations = <PaymentAllocationRequest>[];

    for (final invoice in sorted) {
      if (remaining <= 0) break;

      final allocate = remaining < invoice.balance
          ? remaining
          : invoice.balance;
      allocations.add(
        PaymentAllocationRequest(
          salesDocumentId: invoice.id,
          allocatedAmount: allocate.toStringAsFixed(4),
        ),
      );
      remaining -= allocate;
    }

    if (hiddenLedgerShortfall > 0 && allocations.isNotEmpty) {
      final last = allocations.last;
      final bumped =
          (double.tryParse(last.allocatedAmount) ?? 0) + hiddenLedgerShortfall;
      allocations[allocations.length - 1] = PaymentAllocationRequest(
        salesDocumentId: last.salesDocumentId,
        purchaseDocumentId: last.purchaseDocumentId,
        allocatedAmount: bumped.toStringAsFixed(4),
      );
    }

    return allocations;
  }

  Future<double> fetchPartyBalanceDue(String partyId) async {
    final page = await fetchInvoicesPage(
      SalesDocumentListQuery(
        status: 'finalized',
        partyId: partyId,
        limit: 100,
      ),
    );
    return page.items.fold<double>(
      0,
      (sum, invoice) => sum + (invoice.balance > 0 ? invoice.balance : 0),
    );
  }

  String? _apiDocumentDate(SalesDocumentDraftInput input) {
    final date = input.documentDate;
    if (date == null) return null;
    return DateTimeUtils.toApiIso(
      DateTimeUtils.mergeDateAndTime(
        date: date,
        time: input.documentTime,
      ),
    );
  }
}
