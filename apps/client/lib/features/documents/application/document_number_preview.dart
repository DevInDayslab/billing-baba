import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/command_sync/application/command_sync_providers.dart';
import 'package:billing_baba/features/documents/data/local_document_number_service.dart';
import 'package:billing_baba/features/purchases/purchase_constants.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _localDocumentNumberPattern = RegExp(r'^LOCAL-(\d+)$');

/// Payment-in local series key (no dedicated constant module yet).
const paymentInDocumentSeries = 'PIN';

/// Payment-out local series key.
const paymentOutDocumentSeries = 'POUT';

/// Expense local series key.
const expenseDocumentSeries = 'EXP';

/// Formats a series preview as `{prefix}{number}` (e.g. `INV1`).
String formatDocumentNumberPreview({
  required String prefix,
  required int nextNumber,
}) {
  final trimmed = prefix.trim();
  final safeNumber = nextNumber < 1 ? 1 : nextNumber;
  if (trimmed.isEmpty) return '$safeNumber';
  return '$trimmed$safeNumber';
}

/// Whether [currentNumber] is an unset auto placeholder on a new form.
bool isUnsetDocumentNumber(String? currentNumber) {
  final value = currentNumber?.trim() ?? '';
  return value.isEmpty || value == 'Auto';
}

/// Resolves what to show in a document-number field.
///
/// New forms (no [documentId]) always use the series [preview].
/// Existing documents show the assigned number when present.
String resolveDocumentNumberDisplay({
  required String? documentId,
  required String currentNumber,
  required String? preview,
  bool forceAuto = false,
}) {
  final assigned = currentNumber.trim();
  final hasDocument = documentId != null && documentId.trim().isNotEmpty;
  final usePreview =
      forceAuto ||
      !hasDocument ||
      isUnsetDocumentNumber(assigned);

  if (!usePreview && assigned.isNotEmpty) {
    return assigned;
  }

  final peek = preview?.trim() ?? '';
  if (peek.isNotEmpty) return peek;
  if (!isUnsetDocumentNumber(assigned) && assigned != '1') return assigned;
  return '…';
}

SaleTransactionPrefixType? prefixTypeForDocumentSeries(String documentSeries) {
  return switch (documentSeries) {
    SalesConstants.defaultDocumentSeries => SaleTransactionPrefixType.sale,
    SalesConstants.saleOrderSeries => SaleTransactionPrefixType.saleOrder,
    SalesConstants.estimateSeries => SaleTransactionPrefixType.estimate,
    SalesConstants.challanSeries => SaleTransactionPrefixType.deliveryChallan,
    SalesConstants.proformaSeries => SaleTransactionPrefixType.proformaInvoice,
    SalesConstants.creditNoteSeries => SaleTransactionPrefixType.creditNote,
    paymentInDocumentSeries => SaleTransactionPrefixType.paymentIn,
    PurchaseConstants.purchaseBillSeries => SaleTransactionPrefixType.purchase,
    PurchaseConstants.purchaseOrderSeries =>
      SaleTransactionPrefixType.purchaseOrder,
    PurchaseConstants.purchaseReturnSeries => SaleTransactionPrefixType.debitNote,
    paymentOutDocumentSeries => SaleTransactionPrefixType.paymentOut,
    expenseDocumentSeries => SaleTransactionPrefixType.expense,
    _ => null,
  };
}

String prefixForDocumentSeries(
  SaleInvoiceSettings? settings,
  String documentSeries,
) {
  final type = prefixTypeForDocumentSeries(documentSeries);
  if (type != null && settings != null) {
    return settings.prefixFor(type);
  }
  return documentSeries;
}

/// Peeks the next series number for a document series without allocating it.
final nextDocumentNumberPreviewProvider =
    FutureProvider.family<String, String>((ref, documentSeries) async {
      final businessId = ref.watch(currentBusinessProvider)?.id.trim() ?? '';
      final settings = ref.watch(saleInvoiceSettingsProvider).asData?.value;
      final prefix = prefixForDocumentSeries(settings, documentSeries);
      if (businessId.isEmpty) {
        return formatDocumentNumberPreview(prefix: prefix, nextNumber: 1);
      }

      final next = await ref
          .watch(localDocumentNumberServiceProvider)
          .peekNext(businessId: businessId, documentSeries: documentSeries);
      return formatDocumentNumberPreview(prefix: prefix, nextNumber: next);
    });

/// Sync helper for widgets: loading/error fall back safely.
String watchDocumentNumberPreview(WidgetRef ref, String documentSeries) {
  final settings = ref.watch(saleInvoiceSettingsProvider).asData?.value;
  final fallbackPrefix = prefixForDocumentSeries(settings, documentSeries);
  final asyncPreview = ref.watch(
    nextDocumentNumberPreviewProvider(documentSeries),
  );
  return asyncPreview.when(
    data: (String value) => value,
    loading: () => formatDocumentNumberPreview(
      prefix: fallbackPrefix,
      nextNumber: 1,
    ),
    error: (Object _, StackTrace _) => formatDocumentNumberPreview(
      prefix: fallbackPrefix,
      nextNumber: 1,
    ),
  );
}

int? counterFromLocalDocumentNumber(String localToken) {
  final match = _localDocumentNumberPattern.firstMatch(localToken.trim());
  if (match == null) return null;
  return int.tryParse(match.group(1)!);
}

bool isInternalLocalDocumentNumber(String? value) {
  final trimmed = value?.trim() ?? '';
  return trimmed.startsWith('LOCAL-');
}

String localDocumentNumberFromCounter(int counter) {
  final safe = counter < 1 ? 1 : counter;
  return 'LOCAL-${safe.toString().padLeft(6, '0')}';
}

int? counterFromFormattedDocumentNumber(String formatted, String prefix) {
  final trimmed = formatted.trim();
  final trimmedPrefix = prefix.trim();
  if (trimmedPrefix.isEmpty) {
    return int.tryParse(trimmed);
  }
  if (!trimmed.startsWith(trimmedPrefix)) {
    return null;
  }
  final suffix = trimmed.substring(trimmedPrefix.length);
  if (suffix.isEmpty) {
    return null;
  }
  return int.tryParse(suffix);
}

/// Maps stored numbers (including legacy `LOCAL-*` tokens) for UI display.
String formatStoredDocumentNumberForDisplay({
  required String? documentNumber,
  required String documentSeries,
  SaleInvoiceSettings? settings,
  String fallback = 'Draft',
}) {
  final value = documentNumber?.trim() ?? '';
  if (value.isEmpty) {
    return fallback;
  }
  if (!isInternalLocalDocumentNumber(value)) {
    return value;
  }
  final counter = counterFromLocalDocumentNumber(value);
  if (counter == null) {
    return value;
  }
  final prefix = prefixForDocumentSeries(settings, documentSeries);
  return formatDocumentNumberPreview(prefix: prefix, nextNumber: counter);
}

/// Resolves the `local_document_number` sent with finalize commands.
String resolveLocalDocumentNumberForSync({
  String? explicit,
  String? storedDocumentNumber,
  required String documentSeries,
  SaleInvoiceSettings? settings,
}) {
  for (final candidate in [explicit?.trim(), storedDocumentNumber?.trim()]) {
    if (candidate == null || candidate.isEmpty) {
      continue;
    }
    if (isInternalLocalDocumentNumber(candidate)) {
      return candidate;
    }
  }
  for (final candidate in [explicit?.trim(), storedDocumentNumber?.trim()]) {
    if (candidate == null || candidate.isEmpty) {
      continue;
    }
    final prefix = prefixForDocumentSeries(settings, documentSeries);
    final counter = counterFromFormattedDocumentNumber(candidate, prefix);
    if (counter != null) {
      return localDocumentNumberFromCounter(counter);
    }
  }
  return 'LOCAL-000001';
}

/// Whether a voucher receipt/reference should be allocated from settings + series.
bool receiptNumberNeedsAutoAllocate(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty || isUnsetDocumentNumber(trimmed)) {
    return true;
  }
  // Legacy placeholders before prefix wiring.
  if (trimmed.startsWith('REC-') || trimmed.startsWith('PO-')) {
    return true;
  }
  return false;
}

/// Consumes the next counter for [documentSeries] and returns `{prefix}{n}`.
Future<String> allocateFormattedDocumentNumber({
  required LocalDocumentNumberService numbering,
  required String businessId,
  required String documentSeries,
  required SaleInvoiceSettings? settings,
}) async {
  final local = await numbering.allocate(
    businessId: businessId,
    documentSeries: documentSeries,
  );
  final counter = counterFromLocalDocumentNumber(local) ?? 1;
  final prefix = prefixForDocumentSeries(settings, documentSeries);
  return formatDocumentNumberPreview(prefix: prefix, nextNumber: counter);
}
