import 'dart:io';
import 'dart:typed_data';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/backup/data/backup_exporter.dart';
import 'package:billing_baba/features/backup/data/backup_importer.dart';
import 'package:billing_baba/features/backup/data/pending_restore.dart';
import 'package:billing_baba/features/backup/models/backup_manifest.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tempDir;
  late File liveDb;
  late StorageService storage;
  late Uint8List backupBytes;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('biba-pending-test');
    liveDb = File('${tempDir.path}/billing_baba.sqlite');
    SharedPreferences.setMockInitialValues({
      StorageKeys.lastOpenedBusinessId: 'biz-1',
      StorageKeys.syncDeviceId: 'device-1',
      StorageKeys.syncPullCursor: 'cursor-at-backup',
    });
    storage = StorageService(
      preferences: await SharedPreferences.getInstance(),
    );

    // Backup holds one queued command.
    final db = AppDatabase(NativeDatabase(liveDb));
    await SyncQueue(db).enqueueCommand(
      businessId: 'biz-1',
      command: 'finalize_sale',
      commandId: 'cmd-in-backup',
      payload: {'document_id': 'doc-1'},
      entityType: 'sales_documents',
      entityId: 'doc-1',
    );
    final exported = await BackupExporter(
      database: db,
      storage: storage,
      metadata: SyncMetadataStore(storage),
      paths: BackupDatabasePaths(overrideDatabaseFile: liveDb),
    ).export(businessId: 'biz-1', appVersion: 'test');
    backupBytes = exported.bytes;

    // After the backup the live data moves on: a second command is added.
    await SyncQueue(db).enqueueCommand(
      businessId: 'biz-1',
      command: 'finalize_sale',
      commandId: 'cmd-after-backup',
      payload: {'document_id': 'doc-2'},
      entityType: 'sales_documents',
      entityId: 'doc-2',
    );
    await db.close();
  });

  tearDown(() => tempDir.delete(recursive: true));

  Future<List<String>> commandIds() async {
    final db = AppDatabase(NativeDatabase(liveDb));
    final rows = await db.select(db.syncQueue).get();
    await db.close();
    return rows.map((r) => r.commandId ?? '').toList()..sort();
  }

  BackupImporter importer() => BackupImporter(
    storage: storage,
    metadata: SyncMetadataStore(storage),
  );

  test('staging leaves the live database untouched', () async {
    final pending = PendingRestore(databaseFile: liveDb);
    final manifest = await pending.stage(backupBytes, importer: importer());

    expect(manifest.businessId, 'biz-1');
    expect(pending.hasPending, isTrue);
    expect(await commandIds(), ['cmd-after-backup', 'cmd-in-backup']);
  });

  test(
    'next start puts the backup in place and clears the pending file',
    () async {
      final pending = PendingRestore(databaseFile: liveDb);
      await pending.stage(backupBytes, importer: importer());
      await SyncMetadataStore(
        storage,
      ).setPullCursorFor('biz-1', 'cursor-moved-on');

      final result = await pending.applyIfPending(storage: storage);

      expect(result, isNotNull);
      expect(pending.hasPending, isFalse);
      expect(await commandIds(), ['cmd-in-backup']);
      expect(
        SyncMetadataStore(storage).pullCursorFor('biz-1'),
        'cursor-at-backup',
      );
    },
  );

  test('a bad file is refused at staging and nothing is parked', () async {
    final pending = PendingRestore(databaseFile: liveDb);
    await expectLater(
      pending.stage(Uint8List.fromList([1, 2, 3]), importer: importer()),
      throwsA(anything),
    );
    expect(pending.hasPending, isFalse);
  });

  test('a corrupt parked file keeps current data and is set aside', () async {
    final pending = PendingRestore(databaseFile: liveDb);
    await pending.pendingFile.writeAsBytes([9, 9, 9]);

    final result = await pending.applyIfPending(storage: storage);

    expect(result, isNull);
    expect(pending.hasPending, isFalse);
    expect(pending.failedFile.existsSync(), isTrue);
    expect(await commandIds(), ['cmd-after-backup', 'cmd-in-backup']);
  });

  test('nothing pending is a no-op', () async {
    final result = await PendingRestore(
      databaseFile: liveDb,
    ).applyIfPending(storage: storage);
    expect(result, isNull);
    expect(await commandIds(), ['cmd-after-backup', 'cmd-in-backup']);
  });
}
