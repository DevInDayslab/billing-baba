import 'dart:io';

import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/logging/logging_service.dart';
import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/features/backup/application/backup_service.dart';
import 'package:billing_baba/features/backup/data/backup_exporter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

final autoUpdateBackupServiceProvider = Provider<AutoUpdateBackupService>((
  ref,
) {
  return AutoUpdateBackupService(ref);
});

class AutoUpdateBackupService {
  AutoUpdateBackupService(
    Ref? ref, {
    Directory? backupDirectoryOverride,
    Future<BackupExportResult> Function()? exportBackupFn,
    PackageInfo? packageInfoOverride,
  }) : _ref = ref,
       _backupDirectoryOverride = backupDirectoryOverride,
       _exportBackupFn = exportBackupFn,
       _packageInfoOverride = packageInfoOverride;

  final Ref? _ref;
  final Directory? _backupDirectoryOverride;
  final Future<BackupExportResult> Function()? _exportBackupFn;
  final PackageInfo? _packageInfoOverride;

  static const maxRetainedBackups = 5;

  /// Returns null when no company is open (signed out, or no company yet), as
  /// there is nothing to export and the update must still be able to proceed.
  Future<File?> createPreUpdateBackup() async {
    final BackupExportResult export;
    if (_exportBackupFn != null) {
      export = await _exportBackupFn();
    } else {
      final service = await _ref!.read(backupServiceProvider.future);
      if (!service.hasOpenBusiness) {
        LoggingService.instance.info(
          '[UPDATE] No open company; skipping pre-update backup',
        );
        return null;
      }
      export = await service.exportBackup();
    }
    final packageInfo =
        _packageInfoOverride ?? await PackageInfo.fromPlatform();
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final fileName =
        'backup_${timestamp}_v${packageInfo.version}+${packageInfo.buildNumber}.biba';
    return saveExportToAutoBackupDirectory(
      export,
      fileName: fileName,
    );
  }

  /// Writes a `.biba` export to the app auto-backup directory (same as update
  /// backups and scheduled auto-backup).
  Future<File> saveExportToAutoBackupDirectory(
    BackupExportResult export, {
    String? fileName,
  }) async {
    final dir = await _resolveAutoBackupDirectory();
    await dir.create(recursive: true);

    final resolvedName = fileName ?? export.suggestedFilename;
    final file = File(p.join(dir.path, resolvedName));
    await file.writeAsBytes(export.bytes, flush: true);

    await pruneOldBackupsInDirectory(dir);
    return file;
  }

  Future<Directory> _resolveAutoBackupDirectory() async {
    final backupDir = _backupDirectoryOverride;
    if (backupDir != null) {
      return backupDir;
    }
    if (!kIsWeb && AppPlatform.current.isWindows) {
      final localAppData = Platform.environment['LOCALAPPDATA'];
      if (localAppData != null && localAppData.isNotEmpty) {
        return Directory(
          p.join(localAppData, AppConfig.dataDirectoryName, 'auto_backups'),
        );
      }
    }
    final support = await getApplicationSupportDirectory();
    return Directory(
      p.join(support.path, AppConfig.dataDirectoryName, 'auto_backups'),
    );
  }

  @visibleForTesting
  static Future<void> pruneOldBackupsInDirectory(Directory dir) async {
    final files = <File>[];
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.toLowerCase().endsWith('.biba')) {
        files.add(entity);
      }
    }
    files.sort(
      (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
    );
    for (final file in files.skip(maxRetainedBackups)) {
      try {
        await file.delete();
      } on Object {
        // Best-effort prune.
      }
    }
  }
}
