import 'dart:typed_data';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/features/backup/data/backup_exporter.dart';
import 'package:billing_baba/features/backup/data/backup_importer.dart';
import 'package:billing_baba/features/backup/data/pending_restore.dart';
import 'package:billing_baba/features/backup/models/backup_manifest.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'backup_service.g.dart';

@Riverpod(keepAlive: true)
Future<BackupService> backupService(Ref ref) async {
  final storage = await ref.watch(storageServiceProvider.future);
  final metadata = SyncMetadataStore(storage);
  return BackupService(
    database: ref.watch(appDatabaseProvider),
    storage: storage,
    metadata: metadata,
  );
}

class BackupService {
  BackupService({
    required this.database,
    required this.storage,
    required this.metadata,
    BackupDatabasePaths? paths,
  }) : _paths = paths ?? BackupDatabasePaths();

  final AppDatabase database;
  final StorageService storage;
  final SyncMetadataStore metadata;
  final BackupDatabasePaths _paths;

  String? get _businessId =>
      storage.read(StorageKeys.lastOpenedBusinessId)?.trim();

  /// Backups are scoped to a company, so there must be one to export.
  bool get hasOpenBusiness => _businessId?.isNotEmpty ?? false;

  Future<BackupExportResult> exportBackup() async {
    final businessId = _businessId;
    if (businessId == null || businessId.isEmpty) {
      throw StateError('Open a business before exporting a backup');
    }

    final exporter = BackupExporter(
      database: database,
      storage: storage,
      metadata: metadata,
      paths: _paths,
    );
    return exporter.export(businessId: businessId);
  }

  /// Reads a backup's details without changing anything. Throws
  /// [BackupRestoreException] when the file cannot be restored.
  BillingBabaBackupManifest inspect(Uint8List archiveBytes) => BackupImporter(
    storage: storage,
    metadata: metadata,
    paths: _paths,
  ).validate(archiveBytes);

  /// Checks the backup and parks it; it is put in place on the next app
  /// start (see [PendingRestore]). The app must be restarted to finish.
  Future<BillingBabaBackupManifest> stageRestore(Uint8List archiveBytes) async {
    final databaseFile = await _paths.resolveFromDatabase(database);
    final importer = BackupImporter(
      storage: storage,
      metadata: metadata,
      paths: _paths,
    );
    return PendingRestore(
      databaseFile: databaseFile,
    ).stage(archiveBytes, importer: importer);
  }
}
