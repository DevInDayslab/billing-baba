import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SyncQueue queue;

  setUpAll(() {
    LicenseMutationGate.instance.setLicensed(true);
  });

  tearDownAll(() {
    LicenseMutationGate.instance.setLicensed(false);
  });

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('enqueue → pendingCount == 1', () async {
    await queue.enqueueRowMutation(
      businessId: 'biz-1',
      entityType: 'parties',
      entityId: 'party-1',
      operation: SyncQueueOperation.create,
      payload: {'name': 'Acme'},
    );

    expect(await queue.pendingCount(), 1);
    expect(await queue.count(), 1);
  });

  test('nextPending respects priority (high before normal)', () async {
    await queue.enqueueRowMutation(
      businessId: 'biz-1',
      entityType: 'parties',
      entityId: 'normal',
      operation: SyncQueueOperation.create,
      payload: {'p': 1},
    );
    await queue.enqueueRowMutation(
      businessId: 'biz-1',
      entityType: 'parties',
      entityId: 'high',
      operation: SyncQueueOperation.update,
      payload: {'p': 0},
      priority: SyncQueuePriority.high,
    );

    final next = await queue.nextPending();
    expect(next, isNotNull);
    expect(next!.entityId, 'high');
    expect(next.priority, SyncQueuePriority.high);
  });

  test('markCompleted / markFailed / retry persistence', () async {
    final job = await queue.enqueueRowMutation(
      businessId: 'biz-1',
      entityType: 'leads',
      entityId: 'lead-1',
      operation: SyncQueueOperation.create,
      payload: {'name': 'Sam'},
    );

    await queue.markFailed(job.id, reason: 'network');
    var listed = await queue.listPending();
    expect(listed, isEmpty);

    await queue.retry(job.id);
    listed = await queue.listPending();
    expect(listed, hasLength(1));
    expect(listed.first.lastError, isNull);
    expect(listed.first.status, SyncQueueStatus.pending);

    await queue.markCompleted(job.id);
    expect(await queue.pendingCount(), 0);

    await queue.clearCompleted();
    expect(await queue.listPending(), isEmpty);
  });

  test('streamPendingCount emits', () async {
    final emissions = <int>[];
    final sub = queue.streamPendingCount().listen(emissions.add);

    await queue.enqueueRowMutation(
      businessId: 'biz-1',
      entityType: 'deals',
      entityId: 'deal-1',
      operation: SyncQueueOperation.create,
      payload: {'amount': 100},
    );

    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(emissions, contains(1));

    await sub.cancel();
  });

  test('enqueueCommand sets kind/operation', () async {
    final cmd = await queue.enqueueCommand(
      businessId: 'biz-1',
      command: 'remap_document_number',
      commandId: 'cmd-1',
      payload: {'from': 'LOCAL-1'},
    );
    expect(cmd.kind, SyncQueueKind.command);
    expect(cmd.operation, SyncQueueOperation.command);
    expect(cmd.commandId, 'cmd-1');
  });

  test('remediateDuplicateUnitCreates cancels redundant unit create', () async {
    const businessId = 'biz-units';
    final now = DateTime.utc(2026, 11, 10);
    await db
        .into(db.unitDefinitionsLocal)
        .insert(
          UnitDefinitionsLocalCompanion.insert(
            id: 'server-unit-id',
            businessId: businessId,
            name: 'BAGS',
            shortName: 'Bag',
            createdAt: now,
            updatedAt: now,
            isSystem: const Value(true),
          ),
        );

    final duplicate = await queue.enqueueRowMutation(
      businessId: businessId,
      entityType: 'unit_definitions',
      entityId: 'catalog-unit-id',
      operation: SyncQueueOperation.create,
      payload: {'name': 'BAGS', 'short_name': 'Bag', 'is_system': true},
    );

    final kept = await queue.remediateDuplicateUnitCreates(
      businessId: businessId,
      jobs: [duplicate],
    );
    expect(kept, isEmpty);
    expect(await queue.pendingCount(businessId: businessId), 0);
  });

  test('dedupePendingFinalizeCommands keeps newest per document', () async {
    const businessId = 'biz-dedupe';
    const docId = 'doc-1';

    await queue.enqueueCommand(
      businessId: businessId,
      command: 'finalize_sale',
      commandId: 'cmd-old',
      payload: {'document_id': docId},
      entityType: 'sales_documents',
      entityId: docId,
    );
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await queue.enqueueCommand(
      businessId: businessId,
      command: 'finalize_sale',
      commandId: 'cmd-new',
      payload: {
        'document_id': docId,
        'payment': {'amount': '100', 'payment_mode': 'cash'},
      },
      entityType: 'sales_documents',
      entityId: docId,
    );

    expect(await queue.pendingCount(businessId: businessId), 2);
    final removed = await queue.dedupePendingFinalizeCommands(
      businessId: businessId,
    );
    expect(removed, 1);
    final pending = await queue.listPending(businessId: businessId);
    expect(pending.length, 1);
    expect(pending.single.commandId, 'cmd-new');
  });
}
