import 'dart:io';
import 'dart:typed_data';

import 'package:billing_baba/core/logging/logging_service.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/features/backup/data/backup_importer.dart';
import 'package:billing_baba/features/backup/models/backup_manifest.dart';

/// Restore is applied on the next app start, before anything opens the
/// database.
///
/// Swapping the SQLite file while the running app holds it open is not
/// reliable: closing the live connection can wait forever on whatever is
/// still using it, which left the restore spinning. Instead the checked backup
/// is parked next to the database and put in place at startup.
class PendingRestore {
  PendingRestore({required this.databaseFile});

  final File databaseFile;

  File get pendingFile => File('${databaseFile.path}.pending-restore.biba');
  File get failedFile => File('${databaseFile.path}.failed-restore.biba');

  bool get hasPending => pendingFile.existsSync();

  /// Checks [archiveBytes] and parks it for the next start. Throws
  /// [BackupRestoreException] when the backup cannot be restored, leaving
  /// nothing behind.
  Future<BillingBabaBackupManifest> stage(
    Uint8List archiveBytes, {
    required BackupImporter importer,
  }) async {
    final manifest = importer.validate(archiveBytes);
    final temp = File('${pendingFile.path}.part');
    await temp.writeAsBytes(archiveBytes, flush: true);
    await temp.rename(pendingFile.path);
    return manifest;
  }

  Future<void> cancel() async {
    if (hasPending) await pendingFile.delete();
  }

  /// Startup: puts a parked backup in place. Never throws, so a bad file can
  /// not stop the app from opening; on failure the file is kept as
  /// `.failed-restore.biba` for support and the current data stays.
  Future<BackupRestoreResult?> applyIfPending({
    required StorageService storage,
  }) async {
    if (!hasPending) return null;
    try {
      final bytes = await pendingFile.readAsBytes();
      final importer = BackupImporter(
        storage: storage,
        metadata: SyncMetadataStore(storage),
      );
      // Checked again: the current data is only removed once the backup is
      // known to be good.
      importer.validate(bytes);
      final result = await importer.restore(bytes, databaseFile: databaseFile);
      await pendingFile.delete();
      _log(
        () => LoggingService.instance.info(
          '[BACKUP] Restored backup for business '
          '${result.manifest.businessId} '
          '(${result.restoredQueueJobs} queued changes)',
        ),
      );
      return result;
    } on Object catch (error, stackTrace) {
      _log(
        () => LoggingService.instance.error(
          '[BACKUP] Pending restore failed; keeping current data',
          error,
          stackTrace,
        ),
      );
      try {
        await pendingFile.rename(failedFile.path);
      } on FileSystemException {
        // Leave it; the next start tries again.
      }
      return null;
    }
  }

  /// Logging must never turn a finished restore into a failed one.
  static void _log(void Function() write) {
    try {
      write();
    } on Object {
      // Logging not ready (e.g. very early start); nothing to do.
    }
  }
}
