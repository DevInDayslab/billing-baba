import 'package:billing_baba/features/documents/application/document_number_preview.dart';
import 'package:billing_baba/features/purchases/data/purchase_local_data_source.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/shared/utils/date_time_utils.dart';

/// Mirrors accounting payments into local document rows so party ledger
/// projection matches server balances (payment in/out are not sale invoices).
class PartyPaymentLedgerLocalSync {
  PartyPaymentLedgerLocalSync({
    required SalesLocalDataSource salesLocal,
    required PurchaseLocalDataSource purchaseLocal,
  }) : _salesLocal = salesLocal,
       _purchaseLocal = purchaseLocal;

  final SalesLocalDataSource _salesLocal;
  final PurchaseLocalDataSource _purchaseLocal;

  static const paymentInDocumentType = 'payment_in';
  static const paymentOutDocumentType = 'payment_out';

  Future<void> upsertFromPaymentDto({
    required String businessId,
    required PaymentDto payment,
  }) async {
    if (payment.direction == 'received') {
      await _upsertPaymentIn(businessId: businessId, payment: payment);
      return;
    }
    if (payment.direction == 'paid') {
      await _upsertPaymentOut(businessId: businessId, payment: payment);
    }
  }

  Future<void> softDeletePayment({
    required String paymentId,
    required String direction,
    DateTime? deletedAt,
  }) async {
    final at = (deletedAt ?? DateTime.now()).toUtc();
    if (direction == 'received') {
      await _salesLocal.softDeleteDocument(paymentId, at);
      return;
    }
    if (direction == 'paid') {
      await _purchaseLocal.softDeleteDocument(paymentId, at);
    }
  }

  Future<void> _upsertPaymentIn({
    required String businessId,
    required PaymentDto payment,
  }) async {
    final createdAt = DateTimeUtils.parseApiDateTime(payment.createdAt).toUtc();
    final updatedAt = DateTimeUtils.parseApiDateTime(payment.updatedAt).toUtc();
    final documentDate = _documentDateFromPayment(payment.paymentDate);

    await _salesLocal.upsertDocument(
      id: payment.id,
      businessId: businessId,
      documentType: paymentInDocumentType,
      status: 'finalized',
      documentSeries: paymentInDocumentSeries,
      isGstFormal: false,
      subtotal: payment.amount,
      discountTotal: '0',
      taxAmount: '0',
      totalAmount: payment.amount,
      paidAmount: payment.amount,
      documentDate: documentDate,
      syncVersion: 1,
      createdAt: createdAt,
      updatedAt: updatedAt,
      documentNumber: payment.referenceNumber,
      partyId: payment.partyId,
      paymentMode: payment.paymentMode,
    );
  }

  Future<void> _upsertPaymentOut({
    required String businessId,
    required PaymentDto payment,
  }) async {
    final createdAt = DateTimeUtils.parseApiDateTime(payment.createdAt).toUtc();
    final updatedAt = DateTimeUtils.parseApiDateTime(payment.updatedAt).toUtc();
    final documentDate = _documentDateFromPayment(payment.paymentDate);

    await _purchaseLocal.upsertDocument(
      id: payment.id,
      businessId: businessId,
      documentType: paymentOutDocumentType,
      status: 'finalized',
      documentSeries: paymentOutDocumentSeries,
      isGstFormal: false,
      subtotal: payment.amount,
      discountTotal: '0',
      taxAmount: '0',
      totalAmount: payment.amount,
      paidAmount: payment.amount,
      documentDate: documentDate,
      syncVersion: 1,
      createdAt: createdAt,
      updatedAt: updatedAt,
      documentNumber: payment.referenceNumber,
      partyId: payment.partyId,
      paymentMode: payment.paymentMode,
    );
  }

  String _documentDateFromPayment(String paymentDate) {
    final parsed = DateTime.tryParse(paymentDate);
    if (parsed != null) {
      return DateTime(parsed.year, parsed.month, parsed.day)
          .toIso8601String()
          .split('T')
          .first;
    }
    final trimmed = paymentDate.trim();
    if (trimmed.length >= 10) return trimmed.substring(0, 10);
    return trimmed;
  }
}
