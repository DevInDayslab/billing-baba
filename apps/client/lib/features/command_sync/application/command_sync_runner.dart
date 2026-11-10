import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/sync/engine/device_identity.dart';
import 'package:billing_baba/core/sync/engine/sync_pause_gate.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/models/sync_result.dart';
import 'package:billing_baba/core/sync/network/sync_api.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/command_sync/application/command_ack_applier.dart';
import 'package:billing_baba/features/command_sync/application/document_row_backfill.dart';
import 'package:uuid/uuid.dart';

/// Pushes pending command SyncJobs after row sync completes.
class CommandSyncRunner {
  CommandSyncRunner({
    required SyncApi api,
    required SyncQueue queue,
    required SyncDeviceIdentity identity,
    required CommandAckApplier ackApplier,
    required StorageService storage,
    DocumentRowBackfill? documentRowBackfill,
    this.onCommandConflict,
    this.maxPushMutations = 100,
    Uuid? uuid,
  }) : _api = api,
       _queue = queue,
       _identity = identity,
       _ackApplier = ackApplier,
       _storage = storage,
       _documentRowBackfill = documentRowBackfill,
       _uuid = uuid ?? const Uuid();

  final SyncApi _api;
  final SyncQueue _queue;
  final SyncDeviceIdentity _identity;
  final CommandAckApplier _ackApplier;
  final StorageService _storage;
  final DocumentRowBackfill? _documentRowBackfill;
  final Future<void> Function(SyncJob job, String? code)? onCommandConflict;
  final int maxPushMutations;
  final Uuid _uuid;

  Future<SyncResult> runPending({int? maxPushMutations}) async {
    if (SyncPauseGate.instance.isPaused) {
      return SyncResult.noop(
        message: 'Command sync paused during business switch',
      );
    }

    final businessId = _storage.read(StorageKeys.lastOpenedBusinessId);
    if (businessId == null || businessId.isEmpty) {
      return SyncResult.noop(message: 'No business selected');
    }

    final syncGeneration = SyncPauseGate.instance.generation;

    await _queue.resetRunningToPending(businessId: businessId);
    await _queue.requeueRetryableFailures(businessId: businessId);
    await _queue.requeueFailedCommands(businessId: businessId);
    await _queue.dedupePendingFinalizeCommands(businessId: businessId);
    await _documentRowBackfill?.prepareForRowPush(businessId);

    final pending = await _queue.listPending(businessId: businessId);
    final commandJobs = pending
        .where(
          (job) =>
              job.kind == SyncQueueKind.command &&
              job.businessId == businessId &&
              job.status == SyncQueueStatus.pending,
        )
        .toList();

    if (commandJobs.isEmpty) {
      return SyncResult.noop(message: 'No pending command jobs');
    }

    final inFlightLines = await _queue.listInFlightDocumentLineRows(
      businessId: businessId,
    );

    final readyCommands = <SyncJob>[];
    var deferred = 0;
    for (final job in commandJobs) {
      if (DocumentRowBackfill.commandWaitingOnLines(
        command: job,
        inFlightLineRows: inFlightLines,
      )) {
        deferred += 1;
        continue;
      }
      readyCommands.add(job);
    }

    if (readyCommands.isEmpty) {
      return SyncResult(
        success: true,
        completedAt: DateTime.now().toUtc(),
        message: 'Command sync deferred ($deferred waiting on document lines)',
      );
    }

    final batchLimit = maxPushMutations ?? this.maxPushMutations;
    final deviceId = await _identity.deviceId();
    final appVersion = await _identity.appVersion();

    var uploaded = 0;
    var conflicts = 0;
    var failures = 0;

    for (var offset = 0; offset < readyCommands.length; offset += batchLimit) {
      if (SyncPauseGate.instance.isStale(syncGeneration)) {
        return SyncResult.noop(
          message: 'Command sync aborted during business switch',
        );
      }

      final chunkEnd = (offset + batchLimit).clamp(0, readyCommands.length);
      final chunk = readyCommands.sublist(offset, chunkEnd);

      final mutations = <Map<String, dynamic>>[];
      for (final job in chunk) {
        await _queue.markRunning(job.id);
        final command = job.payload['command']?.toString() ?? '';
        mutations.add({
          'mutation_id': job.mutationId,
          'kind': 'command',
          'command': command,
          'command_id': job.commandId ?? job.mutationId,
          'payload': _commandPayload(job.payload),
          'client_updated_at': job.createdAt.toUtc().toIso8601String(),
        });
      }

      final response = await _api.push(
        deviceId: deviceId,
        appVersion: appVersion,
        body: {
          'device_id': deviceId,
          'client_batch_id': _uuid.v4(),
          'mutations': mutations,
        },
      );

      final byMutation = {for (final job in chunk) job.mutationId: job};

      for (final item in _asList(response['accepted'])) {
        await _handleAccepted(item, byMutation);
        uploaded += 1;
      }
      for (final item in _asList(response['replayed'])) {
        await _handleAccepted(item, byMutation, replayed: true);
        uploaded += 1;
      }
      for (final item in _asList(response['conflicts'])) {
        await _handleConflict(item, byMutation);
        conflicts += 1;
      }
      for (final item in _asList(response['errors'])) {
        await _handleError(item, byMutation, businessId: businessId);
        failures += 1;
      }
    }

    final deferredSuffix = deferred > 0 ? ', deferred=$deferred' : '';
    return SyncResult(
      success: failures == 0,
      completedAt: DateTime.now().toUtc(),
      message:
          'Command sync (push=$uploaded, conflicts=$conflicts, '
          'failures=$failures$deferredSuffix)',
      acceptedCount: uploaded,
      conflictCount: conflicts,
      errorCount: failures,
    );
  }

  Map<String, dynamic> _commandPayload(Map<String, dynamic> payload) {
    final copy = Map<String, dynamic>.from(payload);
    copy.remove('command');
    return copy;
  }

  Future<void> _handleAccepted(
    Map<String, dynamic> item,
    Map<String, SyncJob> byMutation, {
    bool replayed = false,
  }) async {
    final mutationId = item['mutation_id']?.toString();
    final job = mutationId == null ? null : byMutation[mutationId];
    if (job == null) return;

    final command =
        item['command']?.toString() ?? job.payload['command']?.toString() ?? '';
    final result = item['result'];
    final resultMap = result is Map<String, dynamic>
        ? result
        : (result is Map<dynamic, dynamic>
              ? Map<String, dynamic>.from(result)
              : <String, dynamic>{});

    final syncVersion = _readInt(item['sync_version']) ?? 0;
    final updatedAt =
        DateTime.tryParse(
          item['server_updated_at']?.toString() ?? '',
        )?.toUtc() ??
        DateTime.now().toUtc();

    await _ackApplier.apply(
      command: command,
      result: resultMap,
      syncVersion: syncVersion,
      updatedAt: updatedAt,
    );

    final documentRows = _documentRowBackfill;
    if (documentRows != null &&
        const {
          'finalize_sale',
          'finalize_purchase',
          'finalize_credit_note',
          'finalize_debit_note',
        }.contains(command)) {
      final documentId =
          job.payload['document_id']?.toString() ??
          job.entityId ??
          resultMap['document_id']?.toString();
      if (documentId != null && documentId.isNotEmpty) {
        final isSales =
            command == 'finalize_sale' || command == 'finalize_credit_note';
        await documentRows.cancelPendingRowsForFinalizedDocument(
          businessId: job.businessId,
          documentId: documentId,
          isSales: isSales,
        );
      }
    }

    await _queue.markCompleted(job.id);
  }

  Future<void> _handleConflict(
    Map<String, dynamic> item,
    Map<String, SyncJob> byMutation,
  ) async {
    final mutationId = item['mutation_id']?.toString();
    final job = mutationId == null ? null : byMutation[mutationId];
    if (job == null) return;
    await _queue.markConflict(
      job.id,
      reason: item['code']?.toString() ?? 'COMMAND_CONFLICT',
    );
    final code = item['code']?.toString();
    if (onCommandConflict != null) {
      await onCommandConflict!(job, code);
    }
  }

  Future<void> _handleError(
    Map<String, dynamic> item,
    Map<String, SyncJob> byMutation, {
    required String businessId,
  }) async {
    final mutationId = item['mutation_id']?.toString();
    final job = mutationId == null ? null : byMutation[mutationId];
    if (job == null) return;
    final code = item['code']?.toString() ?? 'ERROR';
    final message = item['message']?.toString() ?? '';
    final permanent = code == 'IDEMPOTENCY_PAYLOAD_MISMATCH';

    final missingLines =
        code == 'VALIDATION_ERROR' &&
        message.toLowerCase().contains('without lines');
    if (missingLines && _documentRowBackfill != null) {
      await _documentRowBackfill.prepareForRowPush(businessId);
      await _queue.retry(job.id);
      return;
    }

    if (code == 'NOT_FOUND') {
      await _queue.cancel(job.id);
      return;
    }

    await _queue.markFailed(
      job.id,
      reason: message.isEmpty ? jsonEncode(item) : message,
      nextRetryAt: permanent ? null : _nextRetryAt(job.attemptCount),
    );
  }

  List<Map<String, dynamic>> _asList(Object? value) {
    if (value is! List) return const [];
    return value.whereType<Map>().map(Map<String, dynamic>.from).toList();
  }

  static DateTime _nextRetryAt(int attemptCount) {
    const baseSeconds = [2, 4, 8, 16, 32];
    final index = attemptCount.clamp(0, baseSeconds.length - 1);
    return DateTime.now().toUtc().add(Duration(seconds: baseSeconds[index]));
  }

  int? _readInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }
}
