import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _succeeded = [
  'Invoice INV4 deleted',
  'Estimate EST1 deleted',
  'Challan DC1 deleted',
  'Payment deleted',
  'Stock adjustment deleted',
  'Invoice INV4 cancelled',
  'Bill cancelled',
  'Account deletion cancelled. Your account and data are safe.',
  'Subscription cancelled. Access to Billing Baba is now off. No refund was issued.',
  '2 delivery challan(s) converted to sale',
  'Purchase order converted to bill',
  'Converted to debit note draft',
  'Sharma Enterprises marked as active',
  'Sharma Enterprises marked as inactive',
  'Sharma Enterprises scheduled for deletion in 30 days',
  'You are signed out. Your account will be deleted as scheduled.',
  'Left Sharma Enterprises',
  'Moved "Green Valley Mart" to Retail.',
  'Invitation rejected',
  'Invitation cancelled for Asha',
  'Invitation resent to Asha',
  'Return processed',
  'Imported 4 item(s) to Nazdikwala.',
  'Imported 4 parties',
  'Barcodes assigned to 3 item(s).',
  'Export ready to share',
  'Sample template ready to share or save',
  'Document parsed. Review the fields and save.',
  'Payment recorded',
  // Already green before; must stay green.
  'Business created. Select it from the list to continue.',
  'Sale saved. Ready for a new sale.',
  'Party deleted successfully.',
];

const _failedOrBlocked = [
  'Google sign-in was cancelled.',
  'Payment was cancelled.',
  'Request was cancelled',
  'Stock adjustment could not be deleted',
  'This transaction cannot be deleted from here.',
  'This invoice is already cancelled',
  'This document has already been converted',
  'This document has been cancelled',
  'This item may have been deleted or is unavailable.',
  'Only finalized invoices can be cancelled',
  'Only finalized orders can be converted to a bill',
  'Payment could not be processed. Please try again.',
  'Document parsed, but navigation failed. Open Add Purchase to review.',
  'The business owner cannot be removed',
  'No items were imported',
  'Collaboration API is not ready yet',
  'Imported 4 parties, 1 failed',
  'Only 3 more image(s) can be added',
  'This number is already added',
  'Saved to a different company than expected. Please reopen the Company List.',
  'Delete failed: timeout',
  'Something went wrong.',
];

Future<double> _toastWidth(WidgetTester tester, String message) async {
  late BuildContext context;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (inner) {
          context = inner;
          return const Scaffold();
        },
      ),
    ),
  );
  DesktopAppToast.show(
    context: context,
    message: message,
    duration: Duration.zero,
  );
  await tester.pump();
  final card = find.ancestor(
    of: find.text(message),
    matching: find.byType(DecoratedBox),
  );
  final width = tester.getSize(card.first).width;
  DesktopAppToast.dismiss();
  return width;
}

void main() {
  testWidgets('toast is only as wide as its message, up to a limit', (
    tester,
  ) async {
    final short = await _toastWidth(tester, 'Saved');
    final long = await _toastWidth(tester, 'Could not save. ' * 10);

    expect(short, lessThan(200));
    expect(long, 420);
    expect(tester.takeException(), isNull);
  });

  for (final message in _succeeded) {
    test('success is green: $message', () {
      expect(
        inferToastVariantFromMessage(message),
        DesktopToastVariant.success,
      );
    });
  }

  for (final message in _failedOrBlocked) {
    test('failure is red: $message', () {
      expect(inferToastVariantFromMessage(message), DesktopToastVariant.error);
    });
  }
}
