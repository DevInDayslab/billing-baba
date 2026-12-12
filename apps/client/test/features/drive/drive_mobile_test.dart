import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'drive_fakes.dart';

void main() {
  const phone = Size(360, 740);
  const certificate = 'Sharma Traders GST certificate';

  testWidgets('a tap opens a folder and back returns to the parent', (
    tester,
  ) async {
    await pumpDrive(tester, size: phone);
    await tester.tap(find.text('GST'));
    await tester.pumpAndSettle();
    expect(find.text('Inside GST'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(certificate), findsOneWidget);
  });

  testWidgets('the four views are reachable', (tester) async {
    await pumpDrive(tester, size: phone);
    for (final view in ['recent', 'starred', 'trash', 'myDrive']) {
      final chip = find.byKey(ValueKey('drive-view-$view'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.text(certificate), findsOneWidget);
  });

  testWidgets('a long press selects and taps then add to it', (tester) async {
    await pumpDrive(tester, size: phone);
    await tester.longPress(find.text(certificate));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(find.text('GST'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
  });

  testWidgets('the + button offers New folder and Upload files only', (
    tester,
  ) async {
    await pumpDrive(tester, size: phone);
    await tester.tap(find.byTooltip('New'));
    await tester.pumpAndSettle();
    expect(find.text('New folder'), findsOneWidget);
    expect(find.text('Upload files'), findsOneWidget);
    expect(find.text('Upload folder'), findsNothing);
  });

  testWidgets('the item menu opens as a sheet without overflow', (
    tester,
  ) async {
    await pumpDrive(tester, size: const Size(360, 560));
    await tester.tap(find.byTooltip('File actions').first);
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
