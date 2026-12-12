import 'dart:io';

import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'drive_fakes.dart';

void main() {
  const certificate = 'Sharma Traders GST certificate';
  const bill = 'Electricity bill November';

  testWidgets('an unlicensed business sees the locked state', (tester) async {
    await pumpDrive(tester, as: me(licensed: false));
    expect(
      find.text('Billing Baba Drive is available on paid plans'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Upgrade'), findsOneWidget);
    expect(find.text(certificate), findsNothing);
  });

  testWidgets('a member without access is told to ask the owner', (
    tester,
  ) async {
    await pumpDrive(tester, as: me(access: false, owner: false));
    expect(
      find.text('Ask the business owner for Drive access'),
      findsOneWidget,
    );
    expect(find.text(certificate), findsNothing);
  });

  testWidgets('My Drive: usage, folders, files and the New button', (
    tester,
  ) async {
    await pumpDrive(tester, as: me(owner: false));
    expect(find.text('500.0 MB of 2.00 GB used'), findsOneWidget);
    expect(find.text('GST'), findsOneWidget);
    expect(find.text(certificate), findsOneWidget);
    expect(find.text(bill), findsOneWidget);
    expect(find.text('Inside GST'), findsNothing);
    expect(find.text('New'), findsOneWidget);
    expect(find.text('Manage access'), findsNothing);
  });

  testWidgets('the owner can manage access', (tester) async {
    await pumpDrive(tester);
    expect(find.text('Manage access'), findsOneWidget);
  });

  testWidgets('a folder opens on double click and the breadcrumb goes back', (
    tester,
  ) async {
    await pumpDrive(tester);
    await doubleTap(tester, find.text('GST'));
    expect(find.text('Inside GST'), findsOneWidget);
    expect(find.text(certificate), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, 'My Drive'));
    await tester.pumpAndSettle();
    expect(find.text(certificate), findsOneWidget);
  });

  testWidgets('a slow frame between the two clicks still opens', (
    tester,
  ) async {
    await pumpDrive(tester);
    await tester.tap(find.text('GST'));
    // Real time that the test clock does not see, as on a busy machine.
    sleep(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('GST'));
    await tester.pumpAndSettle();
    expect(find.text('Inside GST'), findsOneWidget);
  });

  testWidgets('Trash shows what was deleted, not its contents', (
    tester,
  ) async {
    await pumpDrive(tester);
    await tester.tap(find.byKey(const ValueKey('drive-view-trash')));
    await tester.pumpAndSettle();
    expect(find.text('Old returns'), findsOneWidget);
    expect(find.text('Inside old returns'), findsNothing);
    expect(find.textContaining('after 30 days'), findsOneWidget);
    expect(find.text('Empty Trash'), findsOneWidget);
  });

  testWidgets('the Type filter narrows the list', (tester) async {
    await pumpDrive(tester);
    await tester.tap(find.byKey(const ValueKey('drive-type-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Images').last);
    await tester.pumpAndSettle();
    expect(find.text(bill), findsOneWidget);
    expect(find.text(certificate), findsNothing);
    expect(find.text('GST'), findsNothing);
  });

  testWidgets('after the plan ends: view-only with a banner', (tester) async {
    await pumpDrive(
      tester,
      as: DriveMe(
        licensed: false,
        hasAccess: true,
        isOwner: true,
        readOnly: true,
        readOnlyUntil: DateTime(2027, 1, 18),
      ),
    );
    expect(find.text(certificate), findsOneWidget);
    expect(
      find.textContaining('Drive is view-only until 18 Jan 2027'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Renew'), findsOneWidget);
    expect(find.text('New'), findsNothing);
    expect(find.text('Manage access'), findsNothing);

    await tester.tap(find.byTooltip('File actions').first);
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(find.text('Share'), findsNothing);
    expect(find.text('Rename'), findsNothing);
    expect(find.text('Move to Trash'), findsNothing);
  });
}
