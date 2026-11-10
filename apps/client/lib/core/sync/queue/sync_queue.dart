import 'dart:convert';

import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:billing_baba/shared/documents/document_line_id.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

/// Single Drift-backed sync queue. Every mutation becomes one [SyncJob].
class SyncQueue {
  SyncQueue(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  Future<void> enqueue(SyncJob job) {
    return _db.into(_db.syncQueue).insert(_toCompanion(job));
  }

  Future<SyncJob> enqueueRowMutation({
    required String businessId,
    required String entityType,
    required String entityId,
    required SyncQueueOperation operation,
    required Map<String, dynamic> payload,
    String? deviceId,
    SyncQueuePriority priority = SyncQueuePriority.normal,
    String? mutationId,
    int baseSyncVersion = 0,
    DateTime? clientUpdatedAt,
  }) {
    assert(
      operation == SyncQueueOperation.create ||
          operation == SyncQueueOperation.update ||
          operation == SyncQueueOperation.delete,
      'Row mutations must use create/update/delete',
    );
    final enriched = SyncJob.withPayloadMeta(
      payload,
      baseSyncVersion: baseSyncVersion,
      clientUpdatedAt: clientUpdatedAt ?? DateTime.now().toUtc(),
    );
    return _enqueue(
      kind: SyncQueueKind.row,
      businessId: businessId,
      deviceId: deviceId,
      entityType: entityType,
      entityId: entityId,
      operation: operation,
      payload: enriched,
      priority: priority,
      mutationId: mutationId,
    );
  }

  Future<SyncJob> enqueueCommand({
    required String businessId,
    required String command,
    required String commandId,
    required Map<String, dynamic> payload,
    String? deviceId,
    String? entityType,
    String? entityId,
    SyncQueuePriority priority = SyncQueuePriority.normal,
  }) {
    final body = <String, dynamic>{
      ...payload,
      'command': command,
    };
    return _enqueue(
      kind: SyncQueueKind.command,
      businessId: businessId,
      deviceId: deviceId,
      entityType: entityType ?? 'command',
      entityId: entityId,
      operation: SyncQueueOperation.command,
      payload: body,
      priority: priority,
      commandId: commandId,
      mutationId: commandId,
    );
  }

  Future<SyncJob?> peek() async {
    final row = await _nextPendingRow();
    return row == null ? null : _fromRow(row);
  }

  Future<SyncJob?> nextPending() async {
    final row = await _nextPendingRow();
    return row == null ? null : _fromRow(row);
  }

  Future<void> markRunning(String jobId) async {
    final row = await _getById(jobId);
    if (row == null) return;
    await _update(
      jobId,
      SyncQueueCompanion(
        status: Value(SyncQueueStatus.running.wire),
        lastAttemptAt: Value(DateTime.now().toUtc()),
        attemptCount: Value(row.attemptCount + 1),
      ),
    );
  }

  Future<void> markCompleted(String jobId) {
    return _update(
      jobId,
      const SyncQueueCompanion(
        status: Value('completed'),
        lastError: Value(null),
        nextRetryAt: Value(null),
      ),
    );
  }

  Future<void> markFailed(
    String jobId, {
    String? reason,
    DateTime? nextRetryAt,
  }) {
    return _update(
      jobId,
      SyncQueueCompanion(
        status: Value(SyncQueueStatus.failed.wire),
        lastError: Value(reason),
        lastAttemptAt: Value(DateTime.now().toUtc()),
        nextRetryAt: Value(nextRetryAt),
      ),
    );
  }

  /// Keeps the local domain payload and retries against [baseSyncVersion].
  Future<SyncJob?> rebaseConflictAndRetry({
    required String jobId,
    required int baseSyncVersion,
    required int rebaseCount,
  }) async {
    final row = await _getById(jobId);
    if (row == null) return null;
    final job = _fromRow(row);
    final clientUpdatedAt =
        DateTime.tryParse(SyncJob.readClientUpdatedAt(job.payload))?.toUtc() ??
        DateTime.now().toUtc();
    final enriched = SyncJob.withPayloadMeta(
      SyncJob.domainOnly(job.payload),
      baseSyncVersion: baseSyncVersion,
      clientUpdatedAt: clientUpdatedAt,
    );
    enriched[SyncJob.conflictRebaseCountKey] = rebaseCount;
    await _update(
      jobId,
      SyncQueueCompanion(
        status: const Value('pending'),
        payload: Value(jsonEncode(enriched)),
        lastError: const Value(null),
        nextRetryAt: const Value(null),
      ),
    );
    return job.copyWith(
      status: SyncQueueStatus.pending,
      payload: enriched,
      clearLastError: true,
      clearNextRetryAt: true,
    );
  }

  /// True when no later non-cancelled job exists for the same entity.
  Future<bool> isLatestMutationForEntity(SyncJob job) async {
    final entityId = job.entityId;
    if (entityId == null || entityId.isEmpty) return true;
    final others = await listJobsForEntity(entityId);
    return !others.any(
      (other) =>
          other.id != job.id &&
          other.entityType == job.entityType &&
          other.status != SyncQueueStatus.cancelled &&
          other.createdAt.isAfter(job.createdAt),
    );
  }

  Future<void> markConflict(String jobId, {String? reason}) {
    return _update(
      jobId,
      SyncQueueCompanion(
        status: Value(SyncQueueStatus.conflict.wire),
        lastError: Value(reason),
        lastAttemptAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> retry(String jobId) {
    return _update(
      jobId,
      const SyncQueueCompanion(
        status: Value('pending'),
        lastError: Value(null),
        nextRetryAt: Value(null),
      ),
    );
  }

  Future<void> cancel(String jobId) {
    return _update(
      jobId,
      const SyncQueueCompanion(status: Value('cancelled')),
    );
  }

  Future<void> clearCompleted({String? businessId}) async {
    await (_db.delete(_db.syncQueue)..where((t) {
          final statusMatch =
              t.status.equals(SyncQueueStatus.completed.wire) |
              t.status.equals(SyncQueueStatus.cancelled.wire);
          if (businessId == null || businessId.isEmpty) {
            return statusMatch;
          }
          return statusMatch & t.businessId.equals(businessId);
        }))
        .go();
  }

  Future<void> clear() async {
    await _db.delete(_db.syncQueue).go();
  }

  Future<int> count() => pendingCount();

  Future<int> pendingCount({DateTime? now, String? businessId}) async {
    final rows = await listPending(now: now, businessId: businessId);
    return rows.length;
  }

  Stream<int> streamPendingCount({String? businessId}) {
    return watchPending(businessId: businessId).map((jobs) => jobs.length);
  }

  Future<List<SyncJob>> listPending({DateTime? now, String? businessId}) async {
    final rows = await _listPendingRows(now: now, businessId: businessId);
    return rows.map(_fromRow).toList();
  }

  /// Line row jobs still uploading (pending or running).
  Future<List<SyncJob>> listInFlightDocumentLineRows({
    required String businessId,
  }) async {
    final rows = await listUnsyncedRowJobs(businessId: businessId);
    return rows
        .where(
          (j) =>
              (j.entityType == 'sales_document_lines' ||
                  j.entityType == 'purchase_document_lines') &&
              (j.status == SyncQueueStatus.pending ||
                  j.status == SyncQueueStatus.running),
        )
        .toList();
  }

  /// Row jobs that have not finished uploading (pending, running, or failed).
  Future<List<SyncJob>> listUnsyncedRowJobs({
    required String businessId,
  }) async {
    final rows =
        await (_db.select(_db.syncQueue)..where((t) {
              final active =
                  t.businessId.equals(businessId) &
                  t.kind.equals(SyncQueueKind.row.wire) &
                  (t.status.equals(SyncQueueStatus.pending.wire) |
                      t.status.equals(SyncQueueStatus.running.wire) |
                      t.status.equals(SyncQueueStatus.failed.wire));
              return active;
            }))
            .get();
    return rows.map(_fromRow).toList();
  }

  Stream<List<SyncJob>> watchPending({String? businessId}) {
    return (_db.select(_db.syncQueue)
          ..where((t) {
            final statusMatch = t.status.equals(SyncQueueStatus.pending.wire);
            if (businessId == null || businessId.isEmpty) {
              return statusMatch;
            }
            return statusMatch & t.businessId.equals(businessId);
          })
          ..orderBy([
            (t) => OrderingTerm.asc(t.priority),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .watch()
        .map((rows) {
          final at = DateTime.now().toUtc();
          return rows
              .where((r) {
                final next = r.nextRetryAt;
                return next == null || !next.isAfter(at);
              })
              .map(_fromRow)
              .toList();
        });
  }

  /// Resets jobs stuck in `running` after a crash back to `pending`.
  Future<int> resetRunningToPending({String? businessId}) async {
    final query = _db.update(_db.syncQueue)
      ..where((t) {
        final running = t.status.equals(SyncQueueStatus.running.wire);
        if (businessId == null || businessId.isEmpty) return running;
        return running & t.businessId.equals(businessId);
      });
    return query.write(
      const SyncQueueCompanion(status: Value('pending')),
    );
  }

  /// Re-queues failed jobs whose [nextRetryAt] has elapsed.
  Future<int> requeueRetryableFailures({
    DateTime? now,
    String? businessId,
  }) async {
    final at = now ?? DateTime.now().toUtc();
    final rows =
        await (_db.select(_db.syncQueue)..where((t) {
              final failed =
                  t.status.equals(SyncQueueStatus.failed.wire) &
                  t.nextRetryAt.isNotNull() &
                  t.nextRetryAt.isSmallerOrEqualValue(at);
              if (businessId == null || businessId.isEmpty) return failed;
              return failed & t.businessId.equals(businessId);
            }))
            .get();
    var count = 0;
    for (final row in rows) {
      await retry(row.id);
      count += 1;
    }
    return count;
  }

  /// Puts failed document line rows back to pending so a header pass can run first.
  Future<int> requeueFailedDocumentLineRows({
    required String businessId,
  }) async {
    final rows =
        await (_db.select(_db.syncQueue)..where((t) {
              final match =
                  t.businessId.equals(businessId) &
                  t.kind.equals(SyncQueueKind.row.wire) &
                  t.status.equals(SyncQueueStatus.failed.wire) &
                  (t.entityType.equals('sales_document_lines') |
                      t.entityType.equals('purchase_document_lines'));
              return match;
            }))
            .get();
    var count = 0;
    for (final row in rows) {
      await retry(row.id);
      count += 1;
    }
    return count;
  }

  /// Retries failed line rows for a document after its header was accepted.
  Future<int> retryFailedLinesForDocument({
    required String businessId,
    required String documentId,
    required bool isSales,
  }) async {
    final lineEntity = isSales
        ? 'sales_document_lines'
        : 'purchase_document_lines';
    final parentKey = isSales ? 'sales_document_id' : 'purchase_document_id';
    final rows =
        await (_db.select(_db.syncQueue)..where((t) {
              return t.businessId.equals(businessId) &
                  t.kind.equals(SyncQueueKind.row.wire) &
                  t.entityType.equals(lineEntity) &
                  t.status.equals(SyncQueueStatus.failed.wire);
            }))
            .get();
  // Filter in Dart for parent id in JSON payload.
    var count = 0;
    for (final row in rows) {
      final job = _fromRow(row);
      final domain = SyncJob.domainOnly(job.payload);
      final parent =
          domain[parentKey]?.toString() ?? job.payload[parentKey]?.toString();
      if (parent != documentId) continue;
      await retry(job.id);
      count += 1;
    }
    return count;
  }

  /// One pending row job per entity — cancels older duplicates (same backfill bug).
  Future<int> remediateDuplicateRowJobsByEntity({
    required String businessId,
  }) async {
    final pending = await listPending(businessId: businessId);
    final groups = <String, List<SyncJob>>{};
    for (final job in pending) {
      if (job.kind != SyncQueueKind.row) continue;
      final entityId = job.entityId;
      if (entityId == null || entityId.isEmpty) continue;
      final key = '${job.entityType}:$entityId';
      groups.putIfAbsent(key, () => []).add(job);
    }

    var cancelled = 0;
    for (final group in groups.values) {
      if (group.length <= 1) continue;
      group.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      for (var i = 1; i < group.length; i++) {
        await cancel(group[i].id);
        cancelled += 1;
      }
    }
    return cancelled;
  }

  /// Keeps the newest pending finalize command per document; cancels duplicates.
  Future<int> dedupePendingFinalizeCommands({String? businessId}) async {
    const finalizeCommands = {
      'finalize_sale',
      'finalize_purchase',
      'finalize_credit_note',
      'finalize_debit_note',
    };

    final rows = await (_db.select(_db.syncQueue)..where((t) {
          final match =
              t.kind.equals(SyncQueueKind.command.wire) &
              t.status.equals(SyncQueueStatus.pending.wire);
          if (businessId == null || businessId.isEmpty) return match;
          return match & t.businessId.equals(businessId);
        })).get();

    final jobs = rows.map(_fromRow).toList();
    final byDocument = <String, List<SyncJob>>{};

    for (final job in jobs) {
      final command = job.payload['command']?.toString() ?? '';
      if (!finalizeCommands.contains(command)) continue;
      final documentId =
          job.payload['document_id']?.toString() ??
          job.entityId ??
          job.payload['documentId']?.toString();
      if (documentId == null || documentId.isEmpty) continue;
      byDocument.putIfAbsent('$command:$documentId', () => []).add(job);
    }

    var cancelled = 0;
    for (final group in byDocument.values) {
      if (group.length <= 1) continue;
      group.sort((a, b) {
        final byRichness = _finalizeCommandRichness(
          b,
        ).compareTo(_finalizeCommandRichness(a));
        if (byRichness != 0) return byRichness;
        final byTime = b.createdAt.compareTo(a.createdAt);
        if (byTime != 0) return byTime;
        return b.mutationId.compareTo(a.mutationId);
      });
      for (var i = 1; i < group.length; i++) {
        await cancel(group[i].id);
        cancelled += 1;
      }
    }
    return cancelled;
  }

  static int _finalizeCommandRichness(SyncJob job) {
    final payload = job.payload;
    var score = 0;
    if (payload['payment'] != null) score += 2;
    if (payload['godown_id'] != null) score += 1;
    return score;
  }

  Future<int> requeueFailedCommands({
    String? businessId,
    int maxAttempts = 8,
  }) async {
    final rows =
        await (_db.select(_db.syncQueue)..where((t) {
              final failed =
                  t.kind.equals(SyncQueueKind.command.wire) &
                  t.status.equals(SyncQueueStatus.failed.wire) &
                  t.attemptCount.isSmallerThanValue(maxAttempts);
              if (businessId == null || businessId.isEmpty) return failed;
              return failed & t.businessId.equals(businessId);
            }))
            .get();
    var count = 0;
    for (final row in rows) {
      await retry(row.id);
      count += 1;
    }
    return count;
  }

  /// Rewrites non-UUID line `entity_id`s so push passes API validation.
  ///
  /// Older clients used counters like `line_4` / `purchase_line_1` as line PKs.
  Future<List<SyncJob>> remediateInvalidLineEntityIds(
    List<SyncJob> jobs,
  ) async {
    final fixed = <SyncJob>[];
    for (final job in jobs) {
      final entityId = job.entityId?.trim();
      final isLineEntity =
          job.entityType == 'sales_document_lines' ||
          job.entityType == 'purchase_document_lines';
      if (!isLineEntity ||
          entityId == null ||
          entityId.isEmpty ||
          isDocumentUuid(entityId)) {
        fixed.add(job);
        continue;
      }

      final newId = newDocumentLineId();
      final domain = SyncJob.domainOnly(job.payload);
      await _remapLocalDocumentLineId(
        entityType: job.entityType,
        businessId: job.businessId,
        oldId: entityId,
        newId: newId,
        payload: domain,
      );
      await _update(
        job.id,
        SyncQueueCompanion(entityId: Value(newId)),
      );
      fixed.add(job.copyWith(entityId: newId));
    }
    return fixed;
  }

  /// Cancels pending unit `create` jobs when that name/short name already exists locally.
  Future<List<SyncJob>> remediateDuplicateUnitCreates({
    required String businessId,
    required List<SyncJob> jobs,
  }) async {
    if (jobs.isEmpty) return jobs;

    final localUnits =
        await (_db.select(_db.unitDefinitionsLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) & t.isDeleted.equals(false),
            ))
            .get();

    final kept = <SyncJob>[];
    for (final job in jobs) {
      if (job.entityType != 'unit_definitions' ||
          job.operation != SyncQueueOperation.create) {
        kept.add(job);
        continue;
      }

      final domain = SyncJob.domainOnly(job.payload);
      final short =
          domain['short_name']?.toString().toLowerCase() ??
          domain['shortName']?.toString().toLowerCase();
      final name = domain['name']?.toString().toLowerCase();
      final entityId = job.entityId;

      var isDuplicate = false;
      for (final unit in localUnits) {
        if (entityId != null &&
            entityId.isNotEmpty &&
            unit.id == entityId &&
            unit.syncVersion > 0) {
          isDuplicate = true;
          break;
        }
        if (short != null && unit.shortName.toLowerCase() == short) {
          isDuplicate = true;
          break;
        }
        if (name != null && unit.name.toLowerCase() == name) {
          isDuplicate = true;
          break;
        }
      }

      if (isDuplicate) {
        await cancel(job.id);
        continue;
      }
      kept.add(job);
    }
    return kept;
  }

  /// Cancels redundant pending unit creates before row push (not only current chunk).
  Future<void> remediatePendingDuplicateUnitCreates({
    required String businessId,
  }) async {
    final pending = await listPending(businessId: businessId);
    final unitJobs = pending
        .where(
          (j) =>
              j.kind == SyncQueueKind.row &&
              j.entityType == 'unit_definitions' &&
              j.operation == SyncQueueOperation.create,
        )
        .toList();
    if (unitJobs.isEmpty) return;
    await remediateDuplicateUnitCreates(businessId: businessId, jobs: unitJobs);
  }

  Future<void> _remapLocalDocumentLineId({
    required String entityType,
    required String businessId,
    required String oldId,
    required String newId,
    required Map<String, dynamic> payload,
  }) async {
    if (entityType == 'sales_document_lines') {
      final documentId = payload['sales_document_id']?.toString();
      final sortOrder = _readInt(payload['sort_order']);
      if (documentId != null && documentId.isNotEmpty && sortOrder != null) {
        final updated =
            await (_db.update(_db.salesDocumentLinesLocal)..where(
                  (t) =>
                      t.businessId.equals(businessId) &
                      t.salesDocumentId.equals(documentId) &
                      t.sortOrder.equals(sortOrder),
                ))
                .write(SalesDocumentLinesLocalCompanion(id: Value(newId)));
        if (updated > 0) return;
      }
      await (_db.update(_db.salesDocumentLinesLocal)..where(
            (t) => t.businessId.equals(businessId) & t.id.equals(oldId),
          ))
          .write(SalesDocumentLinesLocalCompanion(id: Value(newId)));
      return;
    }

    if (entityType == 'purchase_document_lines') {
      final documentId = payload['purchase_document_id']?.toString();
      final sortOrder = _readInt(payload['sort_order']);
      if (documentId != null && documentId.isNotEmpty && sortOrder != null) {
        final updated =
            await (_db.update(_db.purchaseDocumentLinesLocal)..where(
                  (t) =>
                      t.businessId.equals(businessId) &
                      t.purchaseDocumentId.equals(documentId) &
                      t.sortOrder.equals(sortOrder),
                ))
                .write(PurchaseDocumentLinesLocalCompanion(id: Value(newId)));
        if (updated > 0) return;
      }
      await (_db.update(_db.purchaseDocumentLinesLocal)..where(
            (t) => t.businessId.equals(businessId) & t.id.equals(oldId),
          ))
          .write(PurchaseDocumentLinesLocalCompanion(id: Value(newId)));
    }
  }

  int? _readInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  Future<SyncJob> _enqueue({
    required SyncQueueKind kind,
    required String businessId,
    required String entityType,
    required SyncQueueOperation operation,
    required Map<String, dynamic> payload,
    required SyncQueuePriority priority,
    String? deviceId,
    String? entityId,
    String? mutationId,
    String? commandId,
  }) async {
    assertLicensedMutation();
    final id = _uuid.v4();
    final job = SyncJob(
      id: id,
      mutationId: mutationId ?? _uuid.v4(),
      kind: kind,
      entityType: entityType,
      entityId: entityId,
      operation: operation,
      payload: payload,
      businessId: businessId,
      deviceId: deviceId,
      commandId: commandId,
      status: SyncQueueStatus.pending,
      priority: priority,
      createdAt: DateTime.now().toUtc(),
    );
    await enqueue(job);
    return job;
  }

  Future<SyncQueueData?> _getById(String id) {
    return (_db.select(
      _db.syncQueue,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<void> _update(String id, SyncQueueCompanion companion) async {
    await (_db.update(
      _db.syncQueue,
    )..where((t) => t.id.equals(id))).write(companion);
  }

  Future<SyncQueueData?> _nextPendingRow({DateTime? now, String? businessId}) {
    final at = now ?? DateTime.now().toUtc();
    return (_db.select(_db.syncQueue)
          ..where((t) {
            final pending =
                t.status.equals(SyncQueueStatus.pending.wire) &
                (t.nextRetryAt.isNull() |
                    t.nextRetryAt.isSmallerOrEqualValue(at));
            if (businessId == null || businessId.isEmpty) return pending;
            return pending & t.businessId.equals(businessId);
          })
          ..orderBy([
            (t) => OrderingTerm.asc(t.priority),
            (t) => OrderingTerm.asc(t.createdAt),
          ])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<List<SyncQueueData>> _listPendingRows({
    DateTime? now,
    String? businessId,
  }) {
    final at = now ?? DateTime.now().toUtc();
    return (_db.select(_db.syncQueue)
          ..where((t) {
            final pending =
                t.status.equals(SyncQueueStatus.pending.wire) &
                (t.nextRetryAt.isNull() |
                    t.nextRetryAt.isSmallerOrEqualValue(at));
            if (businessId == null || businessId.isEmpty) return pending;
            return pending & t.businessId.equals(businessId);
          })
          ..orderBy([
            (t) => OrderingTerm.asc(t.priority),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
  }

  SyncQueueCompanion _toCompanion(SyncJob job) {
    return SyncQueueCompanion.insert(
      id: job.id,
      mutationId: job.mutationId,
      kind: job.kind.wire,
      entityType: job.entityType,
      entityId: Value(job.entityId),
      operation: job.operation.wire,
      payload: jsonEncode(job.payload),
      businessId: job.businessId,
      deviceId: Value(job.deviceId),
      commandId: Value(job.commandId),
      status: job.status.wire,
      priority: Value(job.priority.value),
      attemptCount: Value(job.attemptCount),
      createdAt: job.createdAt.toUtc(),
      scheduledAt: Value(job.scheduledAt?.toUtc()),
      lastAttemptAt: Value(job.lastAttemptAt?.toUtc()),
      nextRetryAt: Value(job.nextRetryAt?.toUtc()),
      lastError: Value(job.lastError),
    );
  }

  Future<List<SyncJob>> listJobsForEntity(String entityId) async {
    final rows = await (_db.select(
      _db.syncQueue,
    )..where((t) => t.entityId.equals(entityId))).get();
    return rows.map(_fromRow).toList();
  }

  SyncJob _fromRow(SyncQueueData row) {
    Map<String, dynamic> payload;
    try {
      final decoded = jsonDecode(row.payload);
      payload = decoded is Map<String, dynamic>
          ? decoded
          : <String, dynamic>{'value': decoded};
    } on Object {
      payload = <String, dynamic>{'raw': row.payload};
    }

    return SyncJob(
      id: row.id,
      mutationId: row.mutationId,
      kind: SyncQueueKind.fromWire(row.kind),
      entityType: row.entityType,
      entityId: row.entityId,
      operation: SyncQueueOperation.fromWire(row.operation),
      payload: payload,
      businessId: row.businessId,
      deviceId: row.deviceId,
      commandId: row.commandId,
      status: SyncQueueStatus.fromWire(row.status),
      priority: SyncQueuePriority.fromValue(row.priority),
      attemptCount: row.attemptCount,
      createdAt: row.createdAt,
      scheduledAt: row.scheduledAt,
      lastAttemptAt: row.lastAttemptAt,
      nextRetryAt: row.nextRetryAt,
      lastError: row.lastError,
    );
  }
}
