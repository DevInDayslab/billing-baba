import 'package:billing_baba/features/drive/domain/drive_library.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:flutter_test/flutter_test.dart';

DriveFolder folder(
  String id, {
  String? parent,
  String? name,
  String? trashRoot,
  bool starred = false,
}) => DriveFolder.fromJson({
  'id': id,
  'parent_id': parent,
  'name': name ?? id,
  'starred': starred,
  'created_at': '2026-12-01T10:00:00.000Z',
  'trashed_at': trashRoot == null ? null : '2026-12-05T10:00:00.000Z',
  'trash_root_id': trashRoot,
});

DriveFile file(
  String id, {
  String? folderId,
  String? title,
  String? trashRoot,
  int size = 10,
  String mime = 'application/pdf',
  int day = 1,
}) => DriveFile.fromJson({
  'id': id,
  'title': title ?? id,
  'folder_id': folderId,
  'mime_type': mime,
  'file_size': size,
  'created_at': '2026-12-01T10:00:00.000Z',
  'updated_at': DateTime.utc(2026, 12, day).toIso8601String(),
  'trashed_at': trashRoot == null ? null : '2026-12-05T10:00:00.000Z',
  'trash_root_id': trashRoot,
});

List<String> ids(Iterable<DriveItem> items) => [for (final i in items) i.id];

void main() {
  final library = DriveLibrary(
    [
      folder('a'),
      folder('b', parent: 'a'),
      folder('c', parent: 'b', starred: true),
      folder('t', trashRoot: 't'),
    ],
    [
      file('root'),
      file('orphan', folderId: 'gone', day: 9),
      file('in-b', folderId: 'b', size: 5),
      file('in-c', folderId: 'c', size: 7),
      file('in-t', folderId: 't', trashRoot: 't', size: 3),
    ],
  );

  test(
    'children hides trash and lists items with a lost parent at the top',
    () {
      expect(ids(library.children(null)), ['a', 'root', 'orphan']);
      expect(ids(library.children('a')), ['b']);
    },
  );

  test('trash lists the deleted folder once, not what is inside it', () {
    expect(ids(library.trash()), ['t']);
    expect(library.trash().single.size, 3);
  });

  test('the path runs from the top, and a parent loop cannot hang', () {
    expect([for (final f in library.path('c')) f.id], ['a', 'b', 'c']);
    final looped = DriveLibrary([
      folder('x', parent: 'y'),
      folder('y', parent: 'x'),
    ], const []);
    expect(looped.path('x').length, 2);
  });

  test('a folder cannot be moved into itself or below itself', () {
    final moving = library.children(null).where((i) => i.id == 'a');
    expect(library.moveTargets(moving), isEmpty);
    final file = library.children(null).where((i) => i.id == 'root');
    expect([for (final f in library.moveTargets(file)) f.id], ['a', 'b', 'c']);
  });

  test('folder size counts everything inside', () {
    expect(library.folderSize('a'), 12);
  });

  test('recent is files by last change; starred includes folders', () {
    expect(ids(library.recent()).first, 'orphan');
    expect(ids(library.recent()), isNot(contains('in-t')));
    expect(ids(library.starred()), ['c']);
  });

  group('arrange', () {
    final items = DriveLibrary(
      [folder('z', name: 'zeta')],
      [
        file('1', title: 'beta', size: 1),
        file('2', title: 'Alpha', size: 2, mime: 'image/png', day: 20),
      ],
    ).children(null);

    test('folders stay first in both directions; names ignore case', () {
      expect(
        ids(arrange(items, sort: DriveSort.name, ascending: true)),
        ['z', '2', '1'],
      );
      expect(
        ids(arrange(items, sort: DriveSort.name, ascending: false)),
        ['z', '1', '2'],
      );
      expect(
        ids(arrange(items, sort: DriveSort.size, ascending: true)).last,
        '2',
      );
    });

    test('type and date filters', () {
      expect(
        ids(
          arrange(
            items,
            sort: DriveSort.name,
            ascending: true,
            type: DriveType.image,
          ),
        ),
        ['2'],
      );
      expect(
        ids(
          arrange(
            items,
            sort: DriveSort.name,
            ascending: true,
            since: DateTime(2026, 12, 10),
          ),
        ),
        ['2'],
      );
    });
  });

  test('file type and download name', () {
    DriveFile f(String mime, [String ext = '']) => DriveFile.fromJson({
      'id': 'x',
      'title': 'plan',
      'mime_type': mime,
      'extension': ext,
    });
    expect(driveTypeOf(f('text/csv')), DriveType.spreadsheet);
    expect(driveTypeOf(f('application/msword')), DriveType.document);
    expect(driveTypeOf(f('application/zip')), DriveType.other);
    expect(driveFileName(f('application/octet-stream', 'dwg')), 'plan.dwg');
    expect(driveFileName(f('application/octet-stream', 'bin')), 'plan');
  });
}
