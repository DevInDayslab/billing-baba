import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/command_sync/application/command_sync_providers.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/purchases/application/purchase_service.dart';
import 'package:billing_baba/features/purchases/data/purchase_bill_command_repository.dart';
import 'package:billing_baba/features/sales/application/sales_service.dart';
import 'package:billing_baba/features/sales/data/sales_invoice_command_repository.dart';
import 'package:billing_baba/features/sales/models/requests/sales_requests.dart';
import 'package:billing_baba/features/utilities/application/vyapar_history_mapper.dart';
import 'package:billing_baba/features/utilities/data/vyapar_history.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What came across, and what did not (with why).
class ImportHistoryResult {
  const ImportHistoryResult({
    required this.documentCounts,
    required this.paymentCount,
    required this.errors,
    this.balanceGaps = const {},
  });

  final Map<VyaparDocumentKind, int> documentCounts;
  final int paymentCount;
  final List<String> errors;

  /// Per party, what the bills and payments that failed to save would have
  /// added to the balance (+ to receive, - to pay). The opening already left
  /// it out, so the balance is off by this much until it is added by hand.
  final Map<String, double> balanceGaps;

  int get documentCount => documentCounts.values.fold(0, (a, b) => a + b);
}

/// Brings Vyapar's bills and payments into the open company. Parties and
/// items must already be imported (see [VyaparHistoryMapper.withHistory]
/// for the openings that make the balances add up).
///
/// Bills are saved like any bill made in the app: locally first, then
/// synced. Payments are recorded online once the bills have synced, so
/// they can be settled against them oldest first.
Future<ImportHistoryResult> importVyaparHistory(
  WidgetRef ref, {
  required List<VyaparDocument> documents,
  required List<VyaparPayment> payments,
  void Function(int completed, int total)? onProgress,
}) async {
  final total = documents.length + payments.length;
  var done = 0;
  void step() => onProgress?.call(++done, total);

  ref.invalidate(allPartiesListProvider);
  final parties = await ref.read(allPartiesListProvider.future);
  final partyIds = {
    for (final p in parties) p.name.trim().toLowerCase(): p.id,
  };
  ref.invalidate(inventoryItemsProvider);
  await ref.read(inventoryItemsProvider.future);
  // The app may store names in capitals, so match them ignoring case, then
  // key them by the spelling the bills use.
  final idsByLowerName = {
    for (final i in ref.read(inventoryItemListProvider))
      i.name.trim().toLowerCase(): i.id,
  };
  final itemIds = <String, String>{
    for (final d in documents)
      for (final l in d.lines)
        l.itemName.trim(): ?idsByLowerName[l.itemName.trim().toLowerCase()],
  };
  final businessId = ref.read(currentBusinessProvider)?.id ?? '';
  final godownId = await GodownLocalSource(
    ref.read(appDatabaseProvider),
  ).getDefaultGodownId(businessId);

  final counts = <VyaparDocumentKind, int>{};
  final errors = <String>[];
  final gaps = <String, double>{};
  void gap(String party, double amount) {
    if (party.isEmpty || amount.abs() < 0.005) return;
    gaps[party] = (gaps[party] ?? 0) + amount;
  }

  String label(VyaparDocument d) =>
      '${d.kind.label} ${d.number.isEmpty ? '' : '${d.number} '}'
      '(${d.partyName.isEmpty ? 'cash' : d.partyName})';

  for (final (index, d) in documents.indexed) {
    try {
      final partyId = partyIds[d.partyName.trim().toLowerCase()];
      if (d.partyName.isNotEmpty && partyId == null) {
        throw StateError('party "${d.partyName}" was not imported');
      }
      final missing = d.lines
          .map((l) => l.itemName)
          .where((n) => !itemIds.containsKey(n.trim()))
          .toSet();
      if (missing.isNotEmpty) {
        throw StateError('item ${missing.join(', ')} was not imported');
      }
      await _saveDocument(
        ref,
        d,
        partyId: partyId,
        index: index,
        itemIds: itemIds,
        godownId: godownId,
      );
      counts[d.kind] = (counts[d.kind] ?? 0) + 1;
    } on Object catch (error) {
      errors.add('${label(d)}: ${_message(error)}');
      gap(d.partyName, VyaparHistoryMapper.balanceEffect(d));
    }
    step();
  }

  var paymentCount = 0;
  if (payments.isNotEmpty) {
    // Payments are settled against bills on the server, so the bills must
    // be there first.
    final engine = await ref.read(commandAwareSyncEngineProvider.future);
    // Payments are settled against bills on the server, so send the bills
    // first. A failure elsewhere in the queue (another company, an old
    // change) must not hold payments back: a payment whose bills have not
    // arrived is still recorded against the party, only not linked to them.
    await engine.syncNow();
    for (final p in payments) {
      final kind = p.isReceived ? 'Payment in' : 'Payment out';
      final label = '$kind ${p.amount.toStringAsFixed(2)} (${p.partyName})';
      try {
        final partyId = partyIds[p.partyName.trim().toLowerCase()];
        if (partyId == null) {
          throw StateError('party "${p.partyName}" was not imported');
        }
        await _savePayment(ref, p, partyId);
        paymentCount++;
      } on Object catch (error) {
        errors.add('$label: ${_message(error)}');
        gap(p.partyName, VyaparHistoryMapper.paymentEffect(p));
      }
      step();
    }
  }

  return ImportHistoryResult(
    documentCounts: counts,
    paymentCount: paymentCount,
    errors: errors,
    balanceGaps: gaps,
  );
}

Future<void> _saveDocument(
  WidgetRef ref,
  VyaparDocument d, {
  required String? partyId,
  required int index,
  required Map<String, String> itemIds,
  required String? godownId,
}) async {
  final paid = VyaparHistoryMapper.paidAt(d);
  final amount = paid.toStringAsFixed(2);
  final hasPayment = paid > 0;

  switch (d.kind) {
    case VyaparDocumentKind.sale:
      final repo = await ref.read(salesInvoiceCommandRepositoryProvider.future);
      final draft = await repo.saveDraft(
        VyaparHistoryMapper.salesDraft(d, partyId: partyId, index: index),
        itemNameToId: itemIds,
      );
      await repo.finalize(
        documentId: draft.id,
        localDocumentNumber: draft.documentNumber,
        godownId: godownId,
        payment: hasPayment
            ? FinalizeSalePaymentCommand(
                amount: amount,
                paymentMode: d.paymentMode,
              )
            : null,
      );
    case VyaparDocumentKind.saleReturn:
      final repo = await ref.read(salesReturnCommandRepositoryProvider.future);
      final draft = await repo.saveDraft(
        VyaparHistoryMapper.salesDraft(d, partyId: partyId, index: index),
        itemNameToId: itemIds,
      );
      await repo.finalize(
        documentId: draft.id,
        localDocumentNumber: draft.documentNumber,
        godownId: godownId,
        payment: hasPayment
            ? FinalizeSalePaymentCommand(
                amount: amount,
                paymentMode: d.paymentMode,
              )
            : null,
      );
    case VyaparDocumentKind.purchase:
      final repo = await ref.read(purchaseBillCommandRepositoryProvider.future);
      final draft = await repo.saveDraft(
        VyaparHistoryMapper.purchaseDraft(d, partyId: partyId, index: index),
        itemNameToId: itemIds,
      );
      await repo.finalize(
        documentId: draft.id,
        localDocumentNumber: draft.documentNumber,
        godownId: godownId,
        payment: hasPayment
            ? FinalizePurchasePaymentCommand(
                amount: amount,
                paymentMode: d.paymentMode,
              )
            : null,
      );
    case VyaparDocumentKind.purchaseReturn:
      final repo = await ref.read(
        purchaseReturnCommandRepositoryProvider.future,
      );
      final draft = await repo.saveDraft(
        VyaparHistoryMapper.purchaseDraft(d, partyId: partyId, index: index),
        itemNameToId: itemIds,
      );
      await repo.finalize(
        documentId: draft.id,
        localDocumentNumber: draft.documentNumber,
        godownId: godownId,
        payment: hasPayment
            ? FinalizePurchasePaymentCommand(
                amount: amount,
                paymentMode: d.paymentMode,
              )
            : null,
      );
  }
}

Future<void> _savePayment(
  WidgetRef ref,
  VyaparPayment p,
  String partyId,
) async {
  final sales = await ref.read(salesServiceProvider.future);
  final purchases = await ref.read(purchaseServiceProvider.future);
  final allocations = p.isReceived
      ? await sales.buildFifoAllocations(partyId: partyId, amount: p.amount)
      : await purchases.buildFifoAllocations(
          partyId: partyId,
          amount: p.amount,
        );
  final request = CreatePaymentRequest(
    partyId: partyId,
    direction: p.isReceived ? 'received' : 'paid',
    amount: p.amount.toStringAsFixed(4),
    paymentMode: p.paymentMode,
    paymentDate: DateTime(
      p.date.year,
      p.date.month,
      p.date.day,
      12,
    ).toUtc().toIso8601String(),
    referenceNumber: p.reference.isEmpty ? null : p.reference,
    notes: [
      if (p.notes.isNotEmpty) p.notes,
      'Imported from Vyapar',
    ].join('\n'),
    allocations: allocations,
  );
  if (p.isReceived) {
    await sales.createPayment(request);
  } else {
    await purchases.createPayment(request);
  }
}

String _message(Object error) => switch (error) {
  StateError(:final message) => message,
  _ => error.toString().replaceFirst('Exception: ', ''),
};
