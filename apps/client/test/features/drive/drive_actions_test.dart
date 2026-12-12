import 'package:billing_baba/features/drive/application/drive_actions.dart';
import 'package:billing_baba/features/drive/data/drive_api.dart';
import 'package:billing_baba/features/drive/domain/drive_library.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'drive_fakes.dart';

void main() {
  const certificate = 'Sharma Traders GST certificate';
  final items = sampleLibrary().children(null);
  final folder = items.whereType<DriveFolderItem>().first;
  final pdf = items.whereType<DriveFileItem>().first;

  List<DriveAction> of(
    List<DriveItem> selection, {
    bool canWrite = true,
    bool inTrash = false,
  }) => driveActionsFor(selection, canWrite: canWrite, inTrash: inTrash);

  group('which actions are offered', () {
    test('a file can be copied and shared but has no colour', () {
      expect(
        of([pdf]),
        containsAll([DriveAction.copy, DriveAction.share, DriveAction.preview]),
      );
      expect(of([pdf]), isNot(contains(DriveAction.colour)));
    });

    test('a folder has a colour and cannot be copied or shared', () {
      expect(of([folder]), contains(DriveAction.colour));
      expect(of([folder]), isNot(contains(DriveAction.copy)));
      expect(of([folder]), isNot(contains(DriveAction.share)));
    });

    test('several items cannot be renamed or previewed', () {
      expect(of([folder, pdf]), [
        DriveAction.move,
        DriveAction.star,
        DriveAction.download,
        DriveAction.trash,
      ]);
    });

    test('Trash offers restore, delete forever and details', () {
      expect(of([pdf], inTrash: true), [
        DriveAction.restore,
        DriveAction.deleteForever,
        DriveAction.details,
      ]);
    });

    test('view-only offers only ways to look', () {
      expect(of([pdf], canWrite: false), [
        DriveAction.open,
        DriveAction.preview,
        DriveAction.download,
        DriveAction.details,
      ]);
    });
  });

  testWidgets('a failed rename shows the reason and reloads', (tester) async {
    final api = FakeDriveApi()
      ..failure = DriveException('File not found', code: 'NOT_FOUND');
    final loads = TreeLoads();
    await pumpDrive(tester, api: api, loads: loads);
    final before = loads.count;

    await tester.tap(find.byTooltip('File actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('drive-name')), 'New');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(api.calls.single, contains('title: New'));
    expect(find.text('File not found'), findsOneWidget);
    expect(loads.count, greaterThan(before));
  });

  testWidgets('New folder creates it in the open folder', (tester) async {
    final api = FakeDriveApi();
    await pumpDrive(tester, api: api);
    await doubleTap(tester, find.text('GST'));
    await tester.tap(find.text('New'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New folder'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('drive-name')), '2026');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(api.calls.single, 'createFolder 2026 gst');
  });

  testWidgets('a file dragged onto a folder moves into it', (tester) async {
    final api = FakeDriveApi();
    await pumpDrive(tester, api: api);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text(certificate)),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.text('GST')));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(api.calls.single, 'updateFile f1 {folder_id: gst}');
  });

  testWidgets('keyboard: select all, then Delete moves everything to Trash', (
    tester,
  ) async {
    final api = FakeDriveApi();
    await pumpDrive(tester, api: api);
    await tester.tap(find.text(certificate));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(api.calls.single, 'trash [f2, f1] [gst]');
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('F2 renames the selected item', (tester) async {
    await pumpDrive(tester, api: FakeDriveApi());
    await tester.tap(find.text(certificate));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('drive-name')), findsOneWidget);
  });

  testWidgets('opening a file that is gone says so and reloads', (
    tester,
  ) async {
    final api = FakeDriveApi()
      ..failure = DriveException('File not found', code: 'NOT_FOUND');
    final loads = TreeLoads();
    await pumpDrive(tester, api: api, loads: loads);
    final before = loads.count;
    await tester.tap(find.byTooltip('File actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('File not found'), findsOneWidget);
    expect(loads.count, greaterThan(before));
  });
}
