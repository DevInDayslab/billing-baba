import 'dart:async';

import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/features/app_update/application/auto_update_backup_service.dart';
import 'package:billing_baba/features/backup/application/backup_folder_settings.dart';
import 'package:billing_baba/features/backup/application/backup_service.dart';
import 'package:billing_baba/features/backup/data/backup_exporter.dart';
import 'package:billing_baba/features/backup/data/backup_folder_writer.dart';
import 'package:billing_baba/features/backup/backup_constants.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class AutoBackupStatus {
  const AutoBackupStatus({
    required this.lastSuccess,
    required this.lastError,
  });

  final DateTime? lastSuccess;
  final String? lastError;

  String caption({DateFormat? formatter}) {
    final format = formatter ?? DateFormat('dd MMM, hh:mm a');
    final error = lastError?.trim();
    if (error != null && error.isNotEmpty) {
      return error;
    }
    if (lastSuccess != null) {
      return 'Last backup: ${format.format(lastSuccess!.toLocal())}';
    }
    return 'No backup recorded yet';
  }
}

final autoBackupStatusProvider = FutureProvider<AutoBackupStatus>((ref) async {
  ref.watch(currentBusinessProvider);
  final repo = await ref.watch(generalSettingsRepositoryProvider.future);
  return AutoBackupStatus(
    lastSuccess: repo.readLastBackupAt(),
    lastError: repo.readAutoBackupLastError(),
  );
});

final autoBackupServiceProvider = Provider<AutoBackupService>((ref) {
  final service = AutoBackupService(ref);
  ref.onDispose(service.dispose);
  return service;
});

/// Background auto-backup when General settings → Auto Backup is enabled.
class AutoBackupService {
  AutoBackupService(this._ref);

  final Ref _ref;
  Timer? _pollTimer;
  Timer? _retryTimer;
  Future<void>? _inFlight;
  bool _retryScheduled = false;

  Future<void> initialize() async {
    if (kIsWeb) return;
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      kAutoBackupPollInterval,
      (_) => unawaited(evaluate()),
    );
    await evaluate();
  }

  void dispose() {
    _pollTimer?.cancel();
    _retryTimer?.cancel();
  }

  /// Mobile: run on resume when the last backup is older than 24 hours.
  Future<void> onAppResumed() async {
    if (kIsWeb) return;
    if (!AppPlatform.current.isMobile) return;

    final enabled =
        _ref.read(generalSettingsProvider).value?.autoBackupEnabled ?? false;
    if (!enabled) return;

    final repo = await _ref.read(generalSettingsRepositoryProvider.future);
    final last = repo.readLastBackupAt();
    final due =
        last == null ||
        DateTime.now().toUtc().difference(last.toUtc()) >=
            kAutoBackupDailyInterval;
    if (!due) return;

    await evaluate();
  }

  Future<void> evaluate() async {
    if (kIsWeb) return;
    if (_inFlight != null || _retryScheduled) return;

    final settings = _ref.read(generalSettingsProvider).value;
    if (settings == null || !settings.autoBackupEnabled) return;

    final businessId = _ref.read(currentBusinessProvider)?.id;
    if (businessId == null || businessId.isEmpty) return;

    final repo = await _ref.read(generalSettingsRepositoryProvider.future);
    final lastBackup = repo.readLastBackupAt();
    final now = DateTime.now().toUtc();

    final dailyDue =
        lastBackup == null ||
        now.difference(lastBackup.toUtc()) >= kAutoBackupDailyInterval;

    final mutations = await _countMutationsSince(
      businessId: businessId,
      since: lastBackup,
    );
    final changesDue = mutations >= kAutoBackupMutationThreshold;

    if (!dailyDue && !changesDue) return;

    await _runBackup(attempt: 1);
  }

  /// Runs one backup now, whatever the schedule says ("Back up now").
  Future<void> backupNow() => _runBackupBody(attempt: 2, rethrowErrors: true);

  /// Saves to the chosen folder when one is set (desktop), otherwise to the
  /// app's backup folder. Returns a message when the chosen folder could not be
  /// used: the backup is then kept in the app's folder instead, so a backup
  /// always exists.
  Future<String?> _saveExport(BackupExportResult export) async {
    final businessId = export.manifest.businessId;
    if (backupFolderSupported) {
      final folderSettings = _ref.read(backupFolderSettingsProvider.notifier);
      final settings = await _ref.read(backupFolderSettingsProvider.future);
      if (settings.hasCustomFolder) {
        try {
          await folderSettings.withFolder(
            (folder) => const BackupFolderWriter().write(
              folder: folder,
              export: export,
              businessId: businessId,
              keepCount: settings.keepCount,
            ),
          );
          return null;
        } on Object catch (error) {
          debugPrint('AutoBackupService: chosen folder failed: $error');
          await _ref
              .read(autoUpdateBackupServiceProvider)
              .saveExportToAutoBackupDirectory(
                export,
                fileName: 'auto_${export.suggestedFilename}',
              );
          return 'Could not save to ${settings.folderPath}. The backup was '
              'kept in the app folder. Choose the backup folder again.';
        }
      }
    }
    await _ref
        .read(autoUpdateBackupServiceProvider)
        .saveExportToAutoBackupDirectory(
          export,
          fileName: 'auto_${export.suggestedFilename}',
        );
    return null;
  }

  Future<int> _countMutationsSince({
    required String businessId,
    required DateTime? since,
  }) async {
    final db = _ref.read(appDatabaseProvider);
    final query = db.select(db.syncQueue)
      ..where((t) {
        var expr = t.businessId.equals(businessId);
        if (since != null) {
          expr = expr & t.createdAt.isBiggerThanValue(since.toUtc());
        }
        return expr;
      });
    final rows = await query.get();
    return rows.length;
  }

  Future<void> _runBackup({required int attempt}) async {
    if (_inFlight != null) return;
    if (attempt == 2) {
      _retryScheduled = false;
    }

    _inFlight = _runBackupBody(attempt: attempt);
    try {
      await _inFlight;
    } finally {
      _inFlight = null;
    }
  }

  Future<void> _runBackupBody({
    required int attempt,
    bool rethrowErrors = false,
  }) async {
    try {
      final backupService = await _ref.read(backupServiceProvider.future);
      final export = await backupService.exportBackup();
      final folderError = await _saveExport(export);

      final repo = await _ref.read(generalSettingsRepositoryProvider.future);
      final at = DateTime.now();
      await repo.recordLastBackupAt(at);
      if (folderError == null) {
        await repo.clearAutoBackupLastError();
      } else {
        await repo.recordAutoBackupLastError(folderError);
      }
      _retryScheduled = false;
      _retryTimer?.cancel();
      _retryTimer = null;

      _ref
        ..invalidate(lastLocalBackupAtProvider)
        ..invalidate(autoBackupStatusProvider);
    } on Object catch (error, stackTrace) {
      debugPrint(
        'AutoBackupService failed (attempt $attempt): $error\n$stackTrace',
      );

      if (attempt == 1 && !_retryScheduled && !rethrowErrors) {
        _retryScheduled = true;
        _retryTimer?.cancel();
        _retryTimer = Timer(kAutoBackupRetryDelay, () {
          unawaited(_runBackup(attempt: 2));
        });
        return;
      }

      final repo = await _ref.read(generalSettingsRepositoryProvider.future);
      final message = error is StateError
          ? error.message
          : 'Auto backup failed. Open Backup & Restore to retry.';
      await repo.recordAutoBackupLastError(message);
      _retryScheduled = false;
      _ref.invalidate(autoBackupStatusProvider);
      if (rethrowErrors) rethrow;
    }
  }
}
