import 'dart:io';
import 'dart:typed_data';

import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/features/app_update/application/auto_update_backup_service.dart';
import 'package:billing_baba/features/backup/application/backup_service.dart';
import 'package:billing_baba/features/backup/data/backup_exporter.dart';
import 'package:billing_baba/features/backup/models/backup_manifest.dart';
import 'package:drift/native.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'update_test_helpers.dart';

BackupExportResult _exportResult() => BackupExportResult(
  bytes: Uint8List.fromList([1, 2, 3]),
  manifest: BillingBabaBackupManifest(
    version: 1,
    createdAt: '2026-01-01T00:00:00Z',
    schemaVersion: 1,
    businessId: 'biz',
    appVersion: '1.0.0',
    checksums: const {},
  ),
  suggestedFilename: 'x.biba',
);

void main() {
  test('creates backup file with version in name', () async {
    final dir = await Directory.systemTemp.createTemp('auto-backup');
    final service = AutoUpdateBackupService(
      null,
      backupDirectoryOverride: dir,
      packageInfoOverride: testPackageInfo(version: '2.3.4', buildNumber: '9'),
      exportBackupFn: () async => _exportResult(),
    );

    final file = (await service.createPreUpdateBackup())!;
    expect(file.path, contains('backup_'));
    expect(file.path, contains('v2.3.4+9.biba'));
    expect(await file.exists(), isTrue);
    await dir.delete(recursive: true);
  });

  test('skips the backup when no company is open', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dotenv.loadFromString(envString: 'FILE_LOGGING=false');
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService(
      preferences: await SharedPreferences.getInstance(),
    );
    final db = AppDatabase(NativeDatabase.memory());
    final dir = await Directory.systemTemp.createTemp('auto-backup-none');
    final container = ProviderContainer(
      overrides: [
        backupServiceProvider.overrideWith(
          (ref) async => BackupService(
            ref: ref,
            database: db,
            storage: storage,
            metadata: SyncMetadataStore(storage),
          ),
        ),
        autoUpdateBackupServiceProvider.overrideWith(
          (ref) => AutoUpdateBackupService(ref, backupDirectoryOverride: dir),
        ),
      ],
    );

    final file = await container
        .read(autoUpdateBackupServiceProvider)
        .createPreUpdateBackup();

    expect(file, isNull);
    expect(dir.listSync(), isEmpty);
    container.dispose();
    await db.close();
    await dir.delete(recursive: true);
  });

  test('keeps only newest five backups', () async {
    final dir = await Directory.systemTemp.createTemp('auto-backup-prune');
    for (var i = 0; i < 8; i++) {
      final file = File('${dir.path}/backup_old_$i.biba');
      await file.writeAsBytes([i]);
      await file.setLastModified(DateTime(2026, 1, i + 1));
    }
    await AutoUpdateBackupService.pruneOldBackupsInDirectory(dir);
    final remaining = dir.listSync().whereType<File>().toList();
    expect(remaining.length, AutoUpdateBackupService.maxRetainedBackups);
    await dir.delete(recursive: true);
  });

  test('unwritable directory throws', () async {
    final service = AutoUpdateBackupService(
      null,
      backupDirectoryOverride: Directory(
        r'Z:\billing_baba_nonexistent_backup_root',
      ),
      packageInfoOverride: testPackageInfo(),
      exportBackupFn: () async => _exportResult(),
    );
    expect(
      () async => await service.createPreUpdateBackup(),
      throwsA(anything),
    );
  });
}
