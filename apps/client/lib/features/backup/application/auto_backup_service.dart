import 'dart:async';

import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/features/app_update/application/auto_update_backup_service.dart';
import 'package:billing_baba/features/backup/application/backup_service.dart';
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

  Future<void> _runBackupBody({required int attempt}) async {
    try {
      final backupService = await _ref.read(backupServiceProvider.future);
      final export = await backupService.exportBackup();
      final writer = _ref.read(autoUpdateBackupServiceProvider);
      await writer.saveExportToAutoBackupDirectory(
        export,
        fileName: 'auto_${export.suggestedFilename}',
      );

      final repo = await _ref.read(generalSettingsRepositoryProvider.future);
      final at = DateTime.now();
      await repo.recordLastBackupAt(at);
      await repo.clearAutoBackupLastError();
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

      if (attempt == 1 && !_retryScheduled) {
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
    }
  }
}
