import 'package:billing_baba/features/settings/data/notifications_remote_data_source.dart';
import 'package:billing_baba/features/settings/repositories/notifications_repository.dart';
import 'package:billing_baba/features/settings/services/sale_invoice_whatsapp_actions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SaleInvoiceWhatsAppActions.classifyDispatch', () {
    test('maps success when notified', () {
      const result = NotifyDispatchResult(notified: true);
      final outcome = SaleInvoiceWhatsAppActions.classifyDispatch(result);
      expect(outcome.kind, SaleInvoiceWhatsAppOutcomeKind.success);
    });

    test('maps deduped to confirm resend', () {
      const result = NotifyDispatchResult(
        notified: false,
        deduped: true,
        shareUrl: 'https://example.com/invoice/x',
      );
      final outcome = SaleInvoiceWhatsAppActions.classifyDispatch(result);
      expect(outcome.kind, SaleInvoiceWhatsAppOutcomeKind.dedupedConfirmResend);
    });

    test('maps SESSION_WINDOW', () {
      const result = NotifyDispatchResult(
        notified: false,
        errorCode: 'SESSION_WINDOW',
        errorMessage: 'Session closed',
      );
      final outcome = SaleInvoiceWhatsAppActions.classifyDispatch(result);
      expect(outcome.kind, SaleInvoiceWhatsAppOutcomeKind.sessionWindow);
      expect(outcome.message, 'Session closed');
    });

    test('maps phone errors to needPhone', () {
      for (final code in ['INVALID_PHONE', 'PHONE_REQUIRED']) {
        final outcome = SaleInvoiceWhatsAppActions.classifyDispatch(
          NotifyDispatchResult(notified: false, errorCode: code),
        );
        expect(outcome.kind, SaleInvoiceWhatsAppOutcomeKind.needPhone);
      }
    });

    test('maps preview and PDF generation failures', () {
      final preview = SaleInvoiceWhatsAppActions.classifyDispatch(
        const NotifyDispatchResult(
          notified: false,
          errorCode: 'PREVIEW_GENERATION_FAILED',
        ),
      );
      expect(
        preview.kind,
        SaleInvoiceWhatsAppOutcomeKind.previewGenerationFailed,
      );

      final pdf = SaleInvoiceWhatsAppActions.classifyDispatch(
        const NotifyDispatchResult(
          notified: false,
          errorCode: 'PDF_GENERATION_FAILED',
        ),
      );
      expect(pdf.kind, SaleInvoiceWhatsAppOutcomeKind.pdfGenerationFailed);
    });
  });

  group('SaleInvoiceWhatsAppActions.classifyException', () {
    test('maps offline exception', () {
      final outcome = SaleInvoiceWhatsAppActions.classifyException(
        const NotificationOfflineException(),
      );
      expect(outcome.kind, SaleInvoiceWhatsAppOutcomeKind.offline);
    });

    test('maps dispatch exception codes', () {
      final session = SaleInvoiceWhatsAppActions.classifyException(
        const NotificationDispatchException(
          'Ask customer to message first',
          code: 'SESSION_WINDOW',
        ),
      );
      expect(session.kind, SaleInvoiceWhatsAppOutcomeKind.sessionWindow);
    });
  });

  group('SaleInvoiceWhatsAppActions.resolvePartyPhone', () {
    test('normalizes valid 10-digit form phone', () {
      final phone = SaleInvoiceWhatsAppActions.resolvePartyPhone(
        formPhone: '98765 43210',
      );
      expect(phone, '9876543210');
    });

    test('returns null for invalid phone', () {
      expect(
        SaleInvoiceWhatsAppActions.resolvePartyPhone(formPhone: '123'),
        isNull,
      );
    });
  });
}
