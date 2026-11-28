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

  /// Every job the server has not confirmed yet, oldest first.
  ///
  /// Insertion order is causal order (a party is queued before the invoice
  /// that references it). `created_at` only has second precision, so ordering
  /// uses SQLite's rowid.
  Future<List<SyncJob>> listUnresolved({required String businessId}) async {
    final rows = await _unresolvedQuery(businessId).get();
    return rows.map(_fromRow).toList();
  }

  Stream<List<SyncJob>> watchUnresolved({String? businessId}) {
    return _unresolvedQuery(
      businessId,
    ).watch().map((rows) => rows.map(_fromRow).toList());
  }

  /// Collapses all unconfirmed row jobs of one record into a single job.
  ///
  /// Sending them one by one makes every job after the first conflict with the
  /// version the first one just created, which used to drop the latest edit.
  /// The merged job keeps the oldest job's queue position and base version, and
  /// the newest job's mutation id and values.
  Future<void> compactRowJobs({required String businessId}) {
    return _db.transaction(() async {
      final groups = <String, List<SyncJob>>{};
      for (final job in await listUnresolved(businessId: businessId)) {
        final entityId = job.entityId;
        if (job.kind != SyncQueueKind.row || entityId == null) continue;
        groups.putIfAbsent('${job.entityType}:$entityId', () => []).add(job);
      }
      for (final jobs in groups.values) {
        if (jobs.length > 1) await _mergeJobs(jobs);
      }
    });
  }

  Future<void> _mergeJobs(List<SyncJob> jobs) async {
    final first = jobs.first;
    final last = jobs.last;
    var operation = first.operation;
    var domain = SyncJob.domainOnly(first.payload);

    for (final next in jobs.skip(1)) {
      final values = SyncJob.domainOnly(next.payload);
      if (next.operation == SyncQueueOperation.delete) {
        operation = SyncQueueOperation.delete;
        domain = values;
      } else if (operation == SyncQueueOperation.delete) {
        operation = SyncQueueOperation.update;
        domain = values;
      } else {
        domain = {...domain, ...values};
      }
    }

    // Created and deleted before the server ever saw it: nothing to send.
    if (first.operation == SyncQueueOperation.create &&
        operation == SyncQueueOperation.delete &&
        jobs.every((job) => job.attemptCount == 0)) {
      await _deleteJobs(jobs);
      return;
    }

    final hasPending = jobs.any(
      (job) =>
          job.status == SyncQueueStatus.pending ||
          job.status == SyncQueueStatus.running,
    );
    final status = hasPending
        ? SyncQueueStatus.pending
        : (jobs.any((job) => job.status == SyncQueueStatus.failed)
              ? SyncQueueStatus.failed
              : SyncQueueStatus.conflict);
    final attempts = jobs
        .map((job) => job.attemptCount)
        .reduce((a, b) => a > b ? a : b);
    final payload = SyncJob.withPayloadMeta(
      domain,
      baseSyncVersion: SyncJob.readBaseSyncVersion(first.payload),
      clientUpdatedAt:
          DateTime.tryParse(SyncJob.readClientUpdatedAt(last.payload)) ??
          DateTime.now(),
    );

    // Delete first: mutation_id is unique and moves onto the surviving job.
    await _deleteJobs(jobs.skip(1));
    await _update(
      first.id,
      SyncQueueCompanion(
        mutationId: Value(last.mutationId),
        operation: Value(operation.wire),
        payload: Value(jsonEncode(payload)),
        status: Value(status.wire),
        attemptCount: Value(attempts),
        lastError: Value(hasPending ? null : last.lastError),
        nextRetryAt: Value(hasPending ? null : last.nextRetryAt),
      ),
    );
  }

  Future<void> _deleteJobs(Iterable<SyncJob> jobs) async {
    final ids = jobs.map((job) => job.id).toList();
    await (_db.delete(_db.syncQueue)..where((t) => t.id.isIn(ids))).go();
  }

  /// Replaces what a queued row job will send (used to resolve conflicts).
  Future<SyncJob?> rewriteRowJob({
    required String jobId,
    required SyncQueueOperation operation,
    required int baseSyncVersion,
  }) async {
    final row = await _getById(jobId);
    if (row == null) return null;
    final job = _fromRow(row);
    final payload = SyncJob.withPayloadMeta(
      SyncJob.domainOnly(job.payload),
      baseSyncVersion: baseSyncVersion,
      clientUpdatedAt:
          DateTime.tryParse(SyncJob.readClientUpdatedAt(job.payload)) ??
          DateTime.now(),
    );
    await _update(
      jobId,
      SyncQueueCompanion(
        operation: Value(operation.wire),
        payload: Value(jsonEncode(payload)),
        status: const Value('pending'),
        lastError: const Value(null),
        nextRetryAt: const Value(null),
      ),
    );
    return _fromRow((await _getById(jobId))!);
  }

  /// Points queued changes at [newId]: payload references always, and the
  /// record's own jobs when [moveRecord] is set.
  Future<void> replaceQueuedId({
    required String businessId,
    required String oldId,
    required String newId,
    required bool moveRecord,
  }) async {
    for (final job in await listUnresolved(businessId: businessId)) {
      final owns = job.entityId == oldId;
      final refers = job.payload.values.any((value) => value == oldId);
      if (!refers && !(owns && moveRecord)) continue;
      await _update(
        job.id,
        SyncQueueCompanion(
          entityId: owns && moveRecord ? Value(newId) : const Value.absent(),
          payload: Value(
            jsonEncode({
              for (final MapEntry(:key, :value) in job.payload.entries)
                key: value == oldId ? newId : value,
            }),
          ),
        ),
      );
    }
  }

  /// Puts every blocked or failed job back in line (the user tapped Retry).
  Future<int> retryAllBlocked({required String businessId}) {
    final query = _db.update(_db.syncQueue)
      ..where(
        (t) =>
            t.businessId.equals(businessId) &
            t.status.isIn([
              SyncQueueStatus.failed.wire,
              SyncQueueStatus.conflict.wire,
            ]),
      );
    return query.write(
      const SyncQueueCompanion(
        status: Value('pending'),
        attemptCount: Value(0),
        lastError: Value(null),
        nextRetryAt: Value(null),
      ),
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

  /// Re-queues failed commands that have no retry time.
  ///
  /// Older clients stored these with no [nextRetryAt], so the timed retry
  /// pass never saw them and the bill stayed a draft on the server.
  Future<int> requeueFailedCommands({
    String? businessId,
    int maxAttempts = 8,
  }) async {
    final rows =
        await (_db.select(_db.syncQueue)..where((t) {
              final failed =
                  t.kind.equals(SyncQueueKind.command.wire) &
                  t.status.equals(SyncQueueStatus.failed.wire) &
                  t.nextRetryAt.isNull() &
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

  SimpleSelectStatement<$SyncQueueTable, SyncQueueData> _unresolvedQuery(
    String? businessId,
  ) {
    return _db.select(_db.syncQueue)
      ..where((t) {
        final open = t.status.isIn([
          SyncQueueStatus.pending.wire,
          SyncQueueStatus.running.wire,
          SyncQueueStatus.failed.wire,
          SyncQueueStatus.conflict.wire,
        ]);
        if (businessId == null || businessId.isEmpty) return open;
        return open & t.businessId.equals(businessId);
      })
      ..orderBy([
        (_) => OrderingTerm.asc(const CustomExpression<int>('rowid')),
      ]);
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
