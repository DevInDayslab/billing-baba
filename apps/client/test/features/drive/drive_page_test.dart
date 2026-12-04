import 'package:billing_baba/features/drive/application/drive_providers.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:billing_baba/features/drive/presentation/drive_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

DriveMe _me({bool licensed = true, bool access = true, bool owner = true}) =>
    DriveMe(licensed: licensed, hasAccess: access, isOwner: owner);

final _usage = DriveUsage.fromJson({
  'used_bytes': 524288000,
  'quota_bytes': 2147483648,
  'free_bytes': 1623195648,
  'file_count': 2,
  'percent': 24,
  'near_limit': false,
});

final _files = [
  DriveFile.fromJson({
    'id': 'f1',
    'title': 'Sharma Traders GST certificate',
    'category': 'certificate',
    'mime_type': 'application/pdf',
    'file_size': 245760,
    'created_at': '2026-12-01T10:00:00.000Z',
  }),
  DriveFile.fromJson({
    'id': 'f2',
    'title': 'Electricity bill November',
    'category': 'bill',
    'mime_type': 'image/jpeg',
    'file_size': 81920,
    'created_at': '2026-12-02T10:00:00.000Z',
  }),
];

Future<void> _pump(WidgetTester tester, DriveMe me) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        driveMeProvider.overrideWith((ref) async => me),
        driveUsageProvider.overrideWith((ref) async => _usage),
        driveFilesProvider.overrideWith((ref, query) async => _files),
      ],
      child: const MaterialApp(home: DrivePage()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an unlicensed business sees the locked state', (tester) async {
    await _pump(tester, _me(licensed: false));
    expect(
      find.text('Billing Baba Drive is available on paid plans'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Upgrade'), findsOneWidget);
    expect(find.text('Sharma Traders GST certificate'), findsNothing);
  });

  testWidgets('a member without access is told to ask the owner', (
    tester,
  ) async {
    await _pump(tester, _me(access: false, owner: false));
    expect(
      find.text('Ask the business owner for Drive access'),
      findsOneWidget,
    );
    expect(find.text('Sharma Traders GST certificate'), findsNothing);
  });

  testWidgets('with access: usage, files and upload', (tester) async {
    await _pump(tester, _me(owner: false));
    expect(find.text('500.0 MB of 2.00 GB used'), findsOneWidget);
    expect(find.text('Sharma Traders GST certificate'), findsOneWidget);
    expect(find.text('Electricity bill November'), findsOneWidget);
    expect(find.text('Upload'), findsOneWidget);
    expect(find.text('Manage access'), findsNothing);
  });

  testWidgets('the owner can manage access', (tester) async {
    await _pump(tester, _me());
    expect(find.text('Manage access'), findsOneWidget);
  });

  testWidgets('category chips filter the visible list', (tester) async {
    await _pump(tester, _me());
    await tester.tap(find.widgetWithText(ChoiceChip, 'Bill'));
    await tester.pumpAndSettle();
    expect(find.text('Electricity bill November'), findsOneWidget);
    expect(find.text('Sharma Traders GST certificate'), findsNothing);
  });

  testWidgets('after the plan ends: files are view-only with a banner', (
    tester,
  ) async {
    await _pump(
      tester,
      DriveMe(
        licensed: false,
        hasAccess: true,
        isOwner: true,
        readOnly: true,
        readOnlyUntil: DateTime(2027, 1, 18),
      ),
    );
    expect(find.text('Sharma Traders GST certificate'), findsOneWidget);
    expect(
      find.textContaining('Drive is view-only until 18 Jan 2027'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Renew'), findsOneWidget);
    expect(find.text('Upload'), findsNothing);
    expect(find.text('Manage access'), findsNothing);

    await tester.tap(find.byTooltip('File actions').first);
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Share'), findsNothing);
    expect(find.text('Delete'), findsNothing);
  });
}
