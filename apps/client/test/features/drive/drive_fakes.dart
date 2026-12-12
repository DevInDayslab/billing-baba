import 'package:billing_baba/features/drive/application/drive_providers.dart';
import 'package:billing_baba/features/drive/data/drive_api.dart';
import 'package:billing_baba/features/drive/domain/drive_library.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:billing_baba/features/drive/presentation/drive_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

DriveMe me({bool licensed = true, bool access = true, bool owner = true}) =>
    DriveMe(licensed: licensed, hasAccess: access, isOwner: owner);

final usage = DriveUsage.fromJson({
  'used_bytes': 524288000,
  'quota_bytes': 2147483648,
  'free_bytes': 1623195648,
  'file_count': 2,
  'percent': 24,
  'near_limit': false,
});

DriveLibrary sampleLibrary() => DriveLibrary(
  [
    DriveFolder.fromJson({
      'id': 'gst',
      'name': 'GST',
      'created_at': '2026-12-01T10:00:00.000Z',
    }),
    DriveFolder.fromJson({
      'id': 'old',
      'name': 'Old returns',
      'created_at': '2026-11-01T10:00:00.000Z',
      'trashed_at': '2026-12-05T10:00:00.000Z',
      'trash_root_id': 'old',
    }),
  ],
  [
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
    DriveFile.fromJson({
      'id': 'f3',
      'title': 'Inside GST',
      'mime_type': 'application/pdf',
      'file_size': 100,
      'folder_id': 'gst',
      'created_at': '2026-12-03T10:00:00.000Z',
    }),
    DriveFile.fromJson({
      'id': 'f4',
      'title': 'Inside old returns',
      'mime_type': 'application/pdf',
      'file_size': 100,
      'folder_id': 'old',
      'created_at': '2026-11-03T10:00:00.000Z',
      'trashed_at': '2026-12-05T10:00:00.000Z',
      'trash_root_id': 'old',
    }),
  ],
);

/// Records what the screen asked the server to do.
class FakeDriveApi implements DriveApi {
  final calls = <String>[];
  DriveException? failure;

  Future<void> _record(String call) async {
    calls.add(call);
    if (failure != null) throw failure!;
  }

  @override
  Future<void> updateFile(String id, Map<String, Object?> changes) =>
      _record('updateFile $id $changes');

  @override
  Future<void> updateFolder(String id, Map<String, Object?> changes) =>
      _record('updateFolder $id $changes');

  @override
  Future<void> trash(List<String> fileIds, List<String> folderIds) =>
      _record('trash $fileIds $folderIds');

  @override
  Future<void> restore(List<String> fileIds, List<String> folderIds) =>
      _record('restore $fileIds $folderIds');

  @override
  Future<DriveFolder> createFolder(
    String name,
    String? parentId, {
    String? id,
  }) async {
    await _record('createFolder $name $parentId');
    return DriveFolder.fromJson({'id': 'new', 'name': name});
  }

  @override
  Future<String> downloadUrl(String id) async {
    await _record('downloadUrl $id');
    return 'https://example.invalid/$id';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

/// Counts tree loads so tests can see a reload.
class TreeLoads {
  int count = 0;
}

Future<void> pumpDrive(
  WidgetTester tester, {
  DriveMe? as,
  FakeDriveApi? api,
  TreeLoads? loads,
  Size size = const Size(1400, 900),
  ThemeData? theme,
  // Space taken by the app's header and sidebar around the Drive's navigator.
  EdgeInsets shell = EdgeInsets.zero,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        driveMeProvider.overrideWith((ref) async => as ?? me()),
        driveUsageProvider.overrideWith((ref) async => usage),
        driveTreeProvider.overrideWith((ref) async {
          loads?.count++;
          return sampleLibrary();
        }),
        if (api != null) driveApiProvider.overrideWith((ref) async => api),
      ],
      child: MaterialApp(
        theme: theme,
        home: shell == EdgeInsets.zero
            ? const DrivePage()
            : Padding(
                padding: shell,
                child: Navigator(
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (_) => const DrivePage(),
                  ),
                ),
              ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> doubleTap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
