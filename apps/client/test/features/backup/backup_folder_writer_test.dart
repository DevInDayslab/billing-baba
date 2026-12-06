import 'dart:io';
import 'dart:typed_data';

import 'package:billing_baba/features/backup/data/backup_exporter.dart';
import 'package:billing_baba/features/backup/data/backup_folder_writer.dart';
import 'package:billing_baba/features/backup/models/backup_manifest.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

BackupExportResult _export(String businessId) => BackupExportResult(
  bytes: Uint8List.fromList([1, 2, 3]),
  manifest: BillingBabaBackupManifest.fromJson({'business_id': businessId}),
  suggestedFilename: 'billing-baba-$businessId.biba',
);

List<String> _names(Directory dir) =>
    dir.listSync().map((e) => p.basename(e.path)).toList()..sort();

void main() {
  late Directory dir;
  const writer = BackupFolderWriter();

  setUp(() => dir = Directory.systemTemp.createTempSync('bb_backup_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('writes a timestamped file and leaves no temp file', () async {
    final file = await writer.write(
      folder: dir,
      export: _export('biz1'),
      businessId: 'biz1',
      keepCount: 5,
      now: DateTime(2026, 12, 5, 9, 30, 15),
    );
    expect(
      p.basename(file.path),
      'auto_billing-baba-biz1-20261205_093015.biba',
    );
    expect(file.readAsBytesSync(), [1, 2, 3]);
    expect(_names(dir), ['auto_billing-baba-biz1-20261205_093015.biba']);
  });

  test('keeps only the newest N for the business', () async {
    for (var day = 1; day <= 5; day++) {
      await writer.write(
        folder: dir,
        export: _export('biz1'),
        businessId: 'biz1',
        keepCount: 3,
        now: DateTime(2026, 12, day),
      );
    }
    expect(_names(dir), [
      'auto_billing-baba-biz1-20261203_000000.biba',
      'auto_billing-baba-biz1-20261204_000000.biba',
      'auto_billing-baba-biz1-20261205_000000.biba',
    ]);
  });

  test('never deletes other businesses or unrelated files', () async {
    File(p.join(dir.path, 'my-manual-backup.biba')).writeAsBytesSync([0]);
    File(
      p.join(dir.path, 'auto_billing-baba-biz2-20200101_000000.biba'),
    ).writeAsBytesSync([0]);
    File(p.join(dir.path, 'notes.txt')).writeAsStringSync('keep');

    for (var day = 1; day <= 3; day++) {
      await writer.write(
        folder: dir,
        export: _export('biz1'),
        businessId: 'biz1',
        keepCount: 1,
        now: DateTime(2026, 12, day),
      );
    }
    expect(_names(dir), [
      'auto_billing-baba-biz1-20261203_000000.biba',
      'auto_billing-baba-biz2-20200101_000000.biba',
      'my-manual-backup.biba',
      'notes.txt',
    ]);
  });

  test('fails clearly when the folder is gone', () async {
    final missing = Directory(p.join(dir.path, 'unplugged-drive'));
    expect(
      () => writer.write(
        folder: missing,
        export: _export('biz1'),
        businessId: 'biz1',
        keepCount: 5,
      ),
      throwsA(isA<FileSystemException>()),
    );
  });
}
