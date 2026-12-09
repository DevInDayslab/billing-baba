import 'dart:io';

import 'package:billing_baba/features/backup/data/backup_exporter.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

/// Choices offered for "keep the last N automatic backups".
const kBackupKeepCountOptions = [3, 5, 10, 20, 30];
const kDefaultBackupKeepCount = 5;

/// Writes automatic backups into a user-chosen folder and keeps only the
/// newest [keepCount] for the business.
///
/// Only files this writer created for the same business are ever pruned
/// (prefix `auto_billing-baba-<business>-`), so other files the user keeps in
/// that folder, including manual backups, are never touched.
class BackupFolderWriter {
  const BackupFolderWriter();

  static String autoPrefixFor(String businessId) {
    final safe = businessId.replaceAll(RegExp('[^a-zA-Z0-9_-]'), '');
    return 'auto_billing-baba-$safe-';
  }

  static String autoFileNameFor(String businessId, DateTime at) {
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(at);
    return '${autoPrefixFor(businessId)}$stamp.biba';
  }

  Future<File> write({
    required Directory folder,
    required BackupExportResult export,
    required String businessId,
    required int keepCount,
    DateTime? now,
  }) async {
    if (!folder.existsSync()) {
      throw FileSystemException('Backup folder not found', folder.path);
    }
    final name = autoFileNameFor(businessId, now ?? DateTime.now());
    final target = File(p.join(folder.path, name));
    // Write to a temp name first so a half-written file never counts as a
    // backup (and never pushes a good one out of the retention window).
    final temp = File('${target.path}.part');
    await temp.writeAsBytes(export.bytes, flush: true);
    await temp.rename(target.path);
    await prune(folder: folder, businessId: businessId, keepCount: keepCount);
    return target;
  }

  Future<void> prune({
    required Directory folder,
    required String businessId,
    required int keepCount,
  }) async {
    final prefix = autoPrefixFor(businessId);
    final files = <File>[];
    await for (final entity in folder.list()) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name.startsWith(prefix) && name.toLowerCase().endsWith('.biba')) {
        files.add(entity);
      }
    }
    // Names carry a sortable timestamp; newest first.
    files.sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
    for (final file in files.skip(keepCount < 1 ? 1 : keepCount)) {
      try {
        await file.delete();
      } on FileSystemException {
        // Best effort: a locked file is retried on the next backup.
      }
    }
  }
}
