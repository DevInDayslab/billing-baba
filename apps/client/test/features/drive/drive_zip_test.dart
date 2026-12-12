import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:billing_baba/features/drive/data/drive_zip.dart';
import 'package:billing_baba/features/drive/domain/drive_library.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:flutter_test/flutter_test.dart';

DriveFolder folder(String id, String name, [String? parent]) =>
    DriveFolder.fromJson({'id': id, 'name': name, 'parent_id': parent});

DriveFile file(
  String id,
  String title,
  String folderId, {
  bool trashed = false,
}) => DriveFile.fromJson({
  'id': id,
  'title': title,
  'folder_id': folderId,
  'mime_type': 'application/pdf',
  'trashed_at': trashed ? '2026-12-05T10:00:00.000Z' : null,
});

void main() {
  test('same names are both kept', () {
    final root = folder('r', 'R');
    final library = DriveLibrary(
      [root],
      [file('1', 'bill', 'r'), file('2', 'Bill', 'r')],
    );
    expect(zipEntries(library, root).values.toList(), [
      'bill.pdf',
      'Bill (1).pdf',
    ]);
  });

  test('names cannot climb out of the zip', () {
    final root = folder('r', 'R');
    final library = DriveLibrary(
      [root, folder('x', '..', 'r')],
      [file('1', 'a/b', 'x')],
    );
    expect(zipEntries(library, root).values.single, 'file/a b.pdf');
    expect(safeDriveName(r'..\..'), isNot(contains(r'\')));
    expect(safeDriveName(' . '), 'file');
  });

  test('trashed files are left out and subfolders keep their place', () {
    final root = folder('r', 'R');
    final library = DriveLibrary(
      [root, folder('s', 'Sub', 'r')],
      [file('1', 'a', 's'), file('2', 'gone', 'r', trashed: true)],
    );
    expect(zipEntries(library, root).values.toList(), ['Sub/a.pdf']);
  });

  group('building', () {
    late Directory temp;
    setUp(
      () async => temp = await Directory.systemTemp.createTemp('drive_zip'),
    );
    tearDown(() => temp.delete(recursive: true));
    final entries = {
      file('1', 'a', 'r'): 'a.pdf',
      file('2', 'b', 'r'): 'b.pdf',
    };

    test('writes every file', () async {
      final zip = await buildZip(
        entries,
        (f, path) => File(path).writeAsString(f.id),
        target: '${temp.path}/out.zip',
      );
      final read = ZipDecoder().decodeBytes(await zip.readAsBytes());
      expect([for (final f in read.files) f.name], ['a.pdf', 'b.pdf']);
    });

    test('a failed download leaves no half zip behind', () async {
      await expectLater(
        buildZip(entries, (f, path) async {
          if (f.id == '2') throw const HttpException('gone');
          await File(path).writeAsString('x');
        }, target: '${temp.path}/out.zip'),
        throwsA(isA<HttpException>()),
      );
      expect(File('${temp.path}/out.zip').existsSync(), isFalse);
    });
  });
}
