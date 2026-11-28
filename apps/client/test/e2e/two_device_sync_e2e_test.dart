/// Two-device (desktop + mobile) sync against a real, locally running API.
///
/// Runs the production client sync graph end to end: repositories write to
/// Drift and queue jobs, the coordinator pushes/pulls over HTTP, and both
/// devices must converge on the same rows.
///
/// Skipped unless `BB_E2E_API` points at a **local** API with dev login on:
/// `BB_E2E_API=http://127.0.0.1:3000 flutter test test/e2e`
library;

import 'dart:io';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/sync/engine/device_identity.dart';
import 'package:billing_baba/core/sync/engine/sync_coordinator.dart';
import 'package:billing_baba/core/sync/engine/sync_coordinator_factory.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/models/sync_state.dart';
import 'package:billing_baba/core/sync/network/sync_api.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/command_sync/application/command_ack_applier.dart';
import 'package:billing_baba/features/command_sync/application/command_sync_runner.dart';
import 'package:billing_baba/features/documents/data/local_document_number_service.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_remote_data_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_stock_local_data_source.dart';
import 'package:billing_baba/features/inventory/data/item_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_location_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_master_repository.dart';
import 'package:billing_baba/features/inventory/data/unit_local_source.dart';
import 'package:billing_baba/features/inventory/models/requests/item_requests.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:billing_baba/features/parties/data/party_local_source.dart';
import 'package:billing_baba/features/parties/data/party_master_repository.dart';
import 'package:billing_baba/features/parties/data/party_repository.dart';
import 'package:billing_baba/features/parties/models/create_party_request.dart';
import 'package:billing_baba/features/sales/data/sales_invoice_command_repository.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/models/sales_document_draft_input.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:billing_baba/shared/utils/jwt_utils.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:uuid/uuid.dart';

class _MapStorage extends StorageService {
  _MapStorage(this._map, this._token) : super(preferences: null);

  final Map<String, String> _map;
  final String _token;

  @override
  Future<String?> readSecure(String key) async =>
      key == StorageKeys.accessToken ? _token : null;

  @override
  String? read(String key) => _map[key];

  @override
  Future<void> write(String key, String value) async => _map[key] = value;

  @override
  Future<void> remove(String key) async => _map.remove(key);
}

class _Device {
  _Device(String platform, this.dio, String token, this.businessId) {
    deviceId = const Uuid().v4();
    storage = _MapStorage({
      StorageKeys.lastOpenedBusinessId: businessId,
      StorageKeys.syncDeviceId: deviceId,
    }, token);
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db);
    final identity = SyncDeviceIdentity(
      storage,
      packageInfoLoader: () async => PackageInfo(
        appName: 'Billing Baba',
        packageName: 'billing_baba',
        version: '1.4.0',
        buildNumber: '1',
      ),
      platformName: () => platform,
    );
    metadata = SyncMetadataStore(storage);
    final api = SyncApi(dio);
    coordinator = buildSyncCoordinator(
      api: api,
      queue: queue,
      identity: identity,
      metadata: metadata,
      storage: storage,
      db: db,
    );
    commands = CommandSyncRunner(
      api: api,
      queue: queue,
      identity: identity,
      ackApplier: CommandAckApplier(db: db),
      storage: storage,
    );
    parties = PartyMasterRepository(
      local: PartyLocalSource(db),
      syncQueue: queue,
      remote: PartyRepository(dio),
      businessIdReader: () => businessId,
      deviceIdReader: () => deviceId,
    );
    items = ItemMasterRepository(
      local: ItemLocalSource(db),
      syncQueue: queue,
      remote: InventoryRemoteDataSource(dio),
      businessIdReader: () => businessId,
      deviceIdReader: () => deviceId,
      stockLocal: InventoryStockLocalDataSource(db),
      godowns: GodownLocalSource(db),
      itemLocations: ItemLocationLocalSource(db),
    );
    salesLocal = SalesLocalDataSource(db);
    coordinator.commandPush = (onAcked) => commands.runPending(
      maxPushMutations: coordinator.lastMaxPushMutations,
      onAcked: onAcked,
    );
    sales = SalesInvoiceCommandRepository(
      local: salesLocal,
      syncQueue: queue,
      numbering: LocalDocumentNumberService(db),
      businessIdReader: () => businessId,
      deviceIdReader: () => deviceId,
    );
  }

  final Dio dio;
  final String businessId;
  late final String deviceId;
  late final StorageService storage;
  late final AppDatabase db;
  late final SyncQueue queue;
  late final SyncMetadataStore metadata;
  late final SyncCoordinator coordinator;
  late final CommandSyncRunner commands;
  late final PartyMasterRepository parties;
  late final ItemMasterRepository items;
  late final SalesLocalDataSource salesLocal;
  late final SalesInvoiceCommandRepository sales;

  /// One pass exactly as `SyncEngine.syncNow` runs it.
  Future<void> sync({bool allowFailures = false}) async {
    var state = const SyncState(connectivity: SyncConnectivityStatus.online);
    final result = await coordinator.orchestrate(
      currentState: state,
      emit: (update) => state = update(state),
    );
    if (!allowFailures) {
      expect(
        result.success,
        isTrue,
        reason: '${result.message} ${await unsyncedJobs()}',
      );
    }
  }

  Future<List<String>> unsyncedJobs() async {
    final rows = await db.select(db.syncQueue).get();
    return [
      for (final row in rows)
        if (row.status != 'completed' && row.status != 'cancelled')
          '${row.entityType}/${row.operation} ${row.status}: ${row.lastError}',
    ];
  }

  Future<PartyTableData?> party(String id) => parties.local.getById(id);
}

/// Parties are unique by phone number, so every test party needs its own.
String _phone() =>
    '9${(DateTime.now().microsecondsSinceEpoch % 1000000000).toString().padLeft(9, '0')}';

void main() {
  final apiUrl = Platform.environment['BB_E2E_API'];
  final skip = apiUrl == null ? 'Set BB_E2E_API to a local API' : null;

  group('two-device sync (desktop + mobile)', skip: skip, () {
    late Dio dio;
    late String token;
    late String businessId;
    late _Device desktop;
    late _Device mobile;
    var run = 0;

    setUpAll(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      LicenseMutationGate.instance.setLicensed(true);
      final host = Uri.parse(apiUrl!).host;
      if (host != '127.0.0.1' && host != 'localhost') {
        fail('BB_E2E_API must be a local API, got $host');
      }
      dio = Dio(BaseOptions(baseUrl: apiUrl));
      final login = await dio.post<Map<String, dynamic>>(
        '/api/v1/auth/dev-login',
        data: <String, dynamic>{},
      );
      final data = login.data!['data'] as Map<String, dynamic>;
      token = data['access_token'] as String;
      businessId = JwtUtils.businessId(token)!;
      dio.options.headers['authorization'] = 'Bearer $token';
    });

    setUp(() {
      desktop = _Device('macos', dio, token, businessId);
      mobile = _Device('ios', dio, token, businessId);
      run = DateTime.now().microsecondsSinceEpoch;
    });

    tearDown(() async {
      await desktop.db.close();
      await mobile.db.close();
    });

    Future<void> bothSync() async {
      await desktop.sync();
      await mobile.sync();
    }

    SaleLineItem line(String itemId, String name, double qty, {String? id}) =>
        SaleLineItem(
          id: id ?? const Uuid().v4(),
          serverLineId: id,
          itemId: itemId,
          itemName: name,
          qty: qty,
          unit: 'PCS',
          pricePerUnit: 50,
        );

    SalesDocumentDraftInput draft(
      String partyId,
      List<SaleLineItem> lines, {
      String? documentId,
      String? notes,
    }) => SalesDocumentDraftInput(
      documentId: documentId,
      documentType: SalesDocumentType.taxInvoice,
      documentSeries: SalesConstants.defaultDocumentSeries,
      partyId: partyId,
      notes: notes,
      requestedDocumentNumber: documentId == null ? 'E2E$run' : null,
      items: lines,
    );

    test('a new party reaches the other device', () async {
      await mobile.sync();
      final party = await desktop.parties.create(
        CreatePartyRequest(name: 'Create $run', mobile: _phone()),
      );
      await bothSync();
      expect((await mobile.party(party.id))?.name, 'CREATE $run');
    });

    test('several offline edits to one record keep the latest', () async {
      final party = await desktop.parties.create(
        CreatePartyRequest(name: 'Edits $run', mobile: _phone()),
      );
      await bothSync();
      for (final n in [1, 2, 3, 4]) {
        await desktop.parties.update(
          party.id,
          UpdatePartyRequest(notes: 'edit $n'),
        );
      }
      await bothSync();
      expect((await mobile.party(party.id))?.notes, 'edit 4');
      expect(await desktop.unsyncedJobs(), isEmpty);
    });

    test('create then edit offline, never synced in between', () async {
      final party = await desktop.parties.create(
        CreatePartyRequest(name: 'Offline $run', mobile: _phone()),
      );
      await desktop.parties.update(
        party.id,
        const UpdatePartyRequest(notes: 'first'),
      );
      await desktop.parties.update(
        party.id,
        const UpdatePartyRequest(notes: 'second'),
      );
      await bothSync();
      expect((await mobile.party(party.id))?.notes, 'second');
      expect(await desktop.unsyncedJobs(), isEmpty);
    });

    test('clearing a field clears it on the other device', () async {
      final party = await desktop.parties.create(
        CreatePartyRequest(
          name: 'Clear $run',
          email: 'a@example.com',
          mobile: _phone(),
        ),
      );
      await bothSync();
      expect((await mobile.party(party.id))?.email, 'a@example.com');
      await desktop.parties.update(
        party.id,
        const UpdatePartyRequest(email: ''),
      );
      await bothSync();
      expect((await mobile.party(party.id))?.email, isNull);
    });

    test('concurrent edits converge to one value on both devices', () async {
      final party = await desktop.parties.create(
        CreatePartyRequest(name: 'Concurrent $run', mobile: _phone()),
      );
      await bothSync();
      await desktop.parties.update(
        party.id,
        const UpdatePartyRequest(notes: 'from desktop'),
      );
      await mobile.parties.update(
        party.id,
        const UpdatePartyRequest(notes: 'from mobile'),
      );
      await bothSync();
      await bothSync();
      expect((await desktop.party(party.id))?.notes, 'from mobile');
      expect((await mobile.party(party.id))?.notes, 'from mobile');
      expect(await desktop.unsyncedJobs(), isEmpty);
      expect(await mobile.unsyncedJobs(), isEmpty);
    });

    test('delete wins everywhere', () async {
      final party = await desktop.parties.create(
        CreatePartyRequest(name: 'Delete $run', mobile: _phone()),
      );
      await bothSync();
      await mobile.parties.softDelete(party.id);
      await mobile.sync();
      await desktop.sync();
      expect((await desktop.party(party.id))?.isDeleted, isTrue);
    });

    test(
      'offline party + item + finalized invoice sync in a single pass',
      () async {
        await mobile.sync();
        final party = await desktop.parties.create(
          CreatePartyRequest(name: 'Buyer $run', mobile: _phone()),
        );
        final item = await desktop.items.create(
          CreateItemRequest(name: 'Widget $run', baseUnit: 'piece'),
        );
        final doc = await desktop.sales.saveDraft(
          draft(party.id, [line(item.id, item.name, 2)]),
          itemNameToId: const {},
        );
        await desktop.sales.finalize(documentId: doc.id);

        await desktop.sync();
        expect(await desktop.unsyncedJobs(), isEmpty);
        await desktop.sync();
        await mobile.sync();

        final onMobile = await mobile.salesLocal.getDocument(doc.id);
        final onDesktop = await desktop.salesLocal.getDocument(doc.id);
        expect(onMobile?.status, 'finalized');
        expect(onDesktop?.status, 'finalized');
        expect(onMobile?.documentNumber, onDesktop?.documentNumber);
        expect(onMobile?.lines, hasLength(1));
      },
    );

    test('editing a draft invoice offline converges lines', () async {
      final party = await desktop.parties.create(
        CreatePartyRequest(name: 'Draft $run', mobile: _phone()),
      );
      final a = await desktop.items.create(
        CreateItemRequest(name: 'Alpha $run', baseUnit: 'piece'),
      );
      final b = await desktop.items.create(
        CreateItemRequest(name: 'Beta $run', baseUnit: 'piece'),
      );
      final doc = await desktop.sales.saveDraft(
        draft(party.id, [line(a.id, a.name, 1), line(b.id, b.name, 1)]),
        itemNameToId: const {},
      );
      await bothSync();
      final keep = doc.lines.first.id;
      for (final qty in [2.0, 3.0, 4.0]) {
        await desktop.sales.saveDraft(
          draft(
            party.id,
            [line(a.id, a.name, qty, id: keep)],
            documentId: doc.id,
            notes: 'qty $qty',
          ),
          itemNameToId: const {},
        );
      }
      await bothSync();

      final onMobile = await mobile.salesLocal.getDocument(doc.id);
      expect(await desktop.unsyncedJobs(), isEmpty);
      expect(onMobile?.notes, 'qty 4.0');
      expect(onMobile?.lines.map((l) => l.id), [keep]);
      expect(double.parse(onMobile!.lines.single.quantity), 4);
    });

    /// Every synced column of a row, without per-device bookkeeping.
    Future<Map<String, Object?>> columns(
      _Device device,
      String table,
      String id,
    ) async {
      final row = await device.db
          .customSelect(
            'SELECT * FROM $table WHERE id = ?',
            variables: [Variable.withString(id)],
          )
          .getSingle();
      return {...row.data}..removeWhere(
        (key, _) => const {
          'created_at',
          'updated_at',
          'deleted_at',
          'device_id',
          'sync_version',
          'item_count',
        }.contains(key),
      );
    }

    /// Money and quantities are text locally; compare their values.
    Map<String, Object?> normalised(Map<String, Object?> row) => {
      for (final MapEntry(:key, :value) in row.entries)
        key: value is String ? (num.tryParse(value) ?? value) : value,
    };

    test('deleting wins over a concurrent edit', () async {
      final party = await desktop.parties.create(
        CreatePartyRequest(name: 'Gone $run', mobile: _phone()),
      );
      await bothSync();
      await desktop.parties.softDelete(party.id);
      await mobile.parties.update(
        party.id,
        const UpdatePartyRequest(notes: 'still here?'),
      );
      await desktop.sync();
      await mobile.sync();
      await desktop.sync();
      expect((await desktop.party(party.id))?.isDeleted, isTrue);
      expect((await mobile.party(party.id))?.isDeleted, isTrue);
      expect(await mobile.unsyncedJobs(), isEmpty);
    });

    test('invoices numbered offline on two devices both finalize', () async {
      final party = await desktop.parties.create(
        CreatePartyRequest(name: 'Numbers $run', mobile: _phone()),
      );
      final item = await desktop.items.create(
        CreateItemRequest(name: 'Numbered $run', baseUnit: 'piece'),
      );
      await bothSync();

      // Both devices pick the same number while offline.
      Future<String> bill(_Device device) async {
        final doc = await device.sales.saveDraft(
          SalesDocumentDraftInput(
            documentType: SalesDocumentType.taxInvoice,
            documentSeries: SalesConstants.defaultDocumentSeries,
            partyId: party.id,
            requestedDocumentNumber: 'SAME$run',
            items: [line(item.id, item.name, 1)],
          ),
          itemNameToId: const {},
        );
        await device.sales.finalize(documentId: doc.id);
        return doc.id;
      }

      final fromDesktop = await bill(desktop);
      final fromMobile = await bill(mobile);
      await bothSync();
      await bothSync();

      expect(await desktop.unsyncedJobs(), isEmpty);
      expect(await mobile.unsyncedJobs(), isEmpty);
      for (final device in [desktop, mobile]) {
        final a = await device.salesLocal.getDocument(fromDesktop);
        final b = await device.salesLocal.getDocument(fromMobile);
        expect(a?.status, 'finalized');
        expect(b?.status, 'finalized');
        expect(a?.documentNumber, isNotNull);
        expect(b?.documentNumber, isNotNull);
        expect(a?.documentNumber, isNot(b?.documentNumber));
      }
      expect(
        (await desktop.salesLocal.getDocument(fromMobile))?.documentNumber,
        (await mobile.salesLocal.getDocument(fromMobile))?.documentNumber,
      );
    });

    test(
      'a duplicate phone number is reported, then syncs once fixed',
      () async {
        final shared = _phone();
        await desktop.parties.create(
          CreatePartyRequest(name: 'First $run', mobile: shared),
        );
        await desktop.sync();
        final second = await mobile.parties.create(
          CreatePartyRequest(name: 'Second $run', mobile: shared),
        );
        final unrelated = await mobile.parties.create(
          CreatePartyRequest(name: 'Third $run', mobile: _phone()),
        );
        await mobile.sync(allowFailures: true);
        await mobile.sync(allowFailures: true);

        final stuck = await mobile.queue.listUnresolved(
          businessId: businessId,
        );
        expect(stuck.map((job) => job.entityId), [second.id]);
        expect(stuck.single.needsAttention, isTrue);
        expect(stuck.single.lastError, contains('mobile number'));
        expect(stuck.single.lastError, isNot(contains('insert')));
        // The user's own record is untouched, and others still sync.
        expect((await mobile.party(second.id))?.mobile, shared);
        await desktop.sync();
        expect(await desktop.party(unrelated.id), isNotNull);

        await mobile.parties.update(
          second.id,
          UpdatePartyRequest(mobile: _phone()),
        );
        await bothSync();
        await desktop.sync();
        expect(await mobile.unsyncedJobs(), isEmpty);
        expect(await desktop.party(second.id), isNotNull);
      },
    );

    test('a lost server reply does not duplicate anything', () async {
      final party = await desktop.parties.create(
        CreatePartyRequest(name: 'Lost $run', mobile: _phone()),
      );
      final item = await desktop.items.create(
        CreateItemRequest(name: 'Lost $run', baseUnit: 'piece'),
      );
      final doc = await desktop.sales.saveDraft(
        draft(party.id, [line(item.id, item.name, 1)]),
        itemNameToId: const {},
      );
      await desktop.sales.finalize(documentId: doc.id);

      // The server applies each upload, but the reply never arrives: first
      // for the rows, then for the finalize command.
      var drops = 2;
      final dropper = InterceptorsWrapper(
        onResponse: (response, handler) {
          if (response.requestOptions.path.endsWith('/sync/push') &&
              drops > 0) {
            drops -= 1;
            handler.reject(
              DioException.connectionError(
                requestOptions: response.requestOptions,
                reason: 'connection reset',
              ),
            );
            return;
          }
          handler.next(response);
        },
      );
      dio.interceptors.add(dropper);
      addTearDown(() => dio.interceptors.remove(dropper));

      for (var pass = 0; pass < 4; pass++) {
        await desktop.sync(allowFailures: true);
      }
      await mobile.sync();

      expect(drops, 0);
      expect(await desktop.unsyncedJobs(), isEmpty);
      final onMobile = await mobile.salesLocal.getDocument(doc.id);
      expect(onMobile?.status, 'finalized');
      expect(onMobile?.lines, hasLength(1));
    });

    test('both devices end up with identical rows and stock', () async {
      final party = await desktop.parties.create(
        CreatePartyRequest(
          name: 'Full $run',
          legalName: 'Full Traders',
          alias: 'full',
          mobile: _phone(),
          email: 'full@example.com',
          partyGroup: 'Retail',
          areaCode: 'A1',
          gstin: '27ABCDE1234F1Z5',
          stateCode: '27',
          creditLimit: '5000',
          openingBalance: '120',
          notes: 'every field',
        ),
      );
      final item = await desktop.items.create(
        CreateItemRequest(
          name: 'Full $run',
          baseUnit: 'piece',
          description: 'all fields',
          hsnCode: '1001',
          barcode: 'BC$run',
          mrp: '99',
          salePrice: '90',
          purchasePrice: '70',
          reorderLevel: '5',
          defaultTaxRate: '18',
        ),
      );
      final doc = await desktop.sales.saveDraft(
        draft(party.id, [line(item.id, item.name, 3)], notes: 'with notes'),
        itemNameToId: const {},
      );
      await desktop.sales.finalize(documentId: doc.id);
      await bothSync();
      await bothSync();

      for (final (table, id) in [
        ('parties_local', party.id),
        ('items_local', item.id),
        ('sales_documents_local', doc.id),
        ('sales_document_lines_local', doc.lines.single.id),
      ]) {
        expect(
          normalised(await columns(mobile, table, id)),
          normalised(await columns(desktop, table, id)),
          reason: table,
        );
      }

      // Equal is not enough: the entered values must actually have arrived.
      final partyOnMobile = await columns(mobile, 'parties_local', party.id);
      expect(
        [
          for (final key in [
            'legal_name',
            'alias',
            'email',
            'party_group',
            'area_code',
            'gstin',
            'state_code',
            'notes',
          ])
            partyOnMobile[key],
        ],
        [
          'Full Traders',
          'full',
          'full@example.com',
          'Retail',
          'A1',
          '27ABCDE1234F1Z5',
          '27',
          'every field',
        ],
      );
      expect(double.parse('${partyOnMobile['credit_limit']}'), 5000);
      expect(double.parse('${partyOnMobile['opening_balance']}'), 120);
      final itemOnMobile = await columns(mobile, 'items_local', item.id);
      expect(itemOnMobile['description'], 'all fields');
      expect(itemOnMobile['hsn_code'], '1001');
      expect(itemOnMobile['barcode'], 'BC$run');
      expect(double.parse('${itemOnMobile['mrp']}'), 99);
      expect(double.parse('${itemOnMobile['reorder_level']}'), 5);
      expect(double.parse('${itemOnMobile['default_tax_rate']}'), 18);
      expect(
        (await mobile.salesLocal.getDocument(doc.id))?.notes,
        'with notes',
      );

      Future<double> stock(_Device device) async {
        final rows = await InventoryStockLocalDataSource(
          device.db,
        ).listStockLevelRowsForItem(businessId: businessId, itemId: item.id);
        return rows.fold<double>(
          0,
          (sum, row) => sum + double.parse(row.currentQuantity),
        );
      }

      expect(await stock(desktop), -3);
      expect(await stock(mobile), -3);
    });

    test(
      'a new device downloads more rows than fit in one page',
      () async {
        final ids = <String>[];
        for (var i = 0; i < 620; i++) {
          final party = await desktop.parties.create(
            CreatePartyRequest(name: 'Bulk $run $i', mobile: _phone()),
          );
          ids.add(party.id);
        }
        await desktop.sync();
        expect(await desktop.unsyncedJobs(), isEmpty);

        await mobile.sync();
        final rows = await mobile.db.select(mobile.db.partiesLocal).get();
        final received = rows.map((row) => row.id).toSet();
        expect(ids.where((id) => !received.contains(id)), isEmpty);
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );

    /// Saves a unit the way the first-run catalog does.
    Future<void> addUnit(
      _Device device,
      String id,
      String name,
      String shortName,
    ) async {
      final now = DateTime.now().toUtc();
      await UnitLocalSource(device.db).upsertRow(
        id: id,
        businessId: device.businessId,
        name: name,
        shortName: shortName,
        syncVersion: 0,
        createdAt: now,
        updatedAt: now,
        isSystem: true,
      );
      await device.queue.enqueueRowMutation(
        businessId: device.businessId,
        entityType: 'unit_definitions',
        entityId: id,
        operation: SyncQueueOperation.create,
        payload: {
          'name': name,
          'short_name': shortName,
          'decimal_places': 0,
          'is_system': true,
          'is_active': true,
        },
      );
    }

    Future<List<String>> unitIds(_Device device, String name) async {
      final units = await UnitLocalSource(
        device.db,
      ).listActive(device.businessId);
      return [
        for (final unit in units)
          if (unit.name == name) unit.id,
      ];
    }

    test('two devices creating the same unit end up sharing one', () async {
      final first = const Uuid().v4();
      final second = const Uuid().v4();
      await addUnit(desktop, first, 'CRATE$run', 'Cr$run');
      await desktop.sync();
      await addUnit(mobile, second, 'CRATE$run', 'Crt$run');
      await bothSync();

      expect(await mobile.unsyncedJobs(), isEmpty);
      expect(await unitIds(mobile, 'CRATE$run'), [first]);
    });

    test('a unit id owned by another business is replaced', () async {
      // Built-in units had one id for every business.
      final shared = const Uuid().v4();
      final login = await dio.post<Map<String, dynamic>>(
        '/api/v1/auth/review-login',
        data: {'phone': '9876543210', 'otp': '123456'},
      );
      final otherToken =
          (login.data!['data'] as Map<String, dynamic>)['access_token']
              as String;
      final otherDio = Dio(BaseOptions(baseUrl: dio.options.baseUrl))
        ..options.headers['authorization'] = 'Bearer $otherToken';
      final other = _Device(
        'ios',
        otherDio,
        otherToken,
        JwtUtils.businessId(otherToken)!,
      );
      addTearDown(other.db.close);
      await addUnit(other, shared, 'DRUM$run', 'Dr$run');
      await other.sync();

      await addUnit(desktop, shared, 'SACK$run', 'Sk$run');
      await bothSync();

      expect(await desktop.unsyncedJobs(), isEmpty);
      final onDesktop = await unitIds(desktop, 'SACK$run');
      expect(onDesktop, hasLength(1));
      expect(onDesktop.single, isNot(shared));
      expect(await unitIds(mobile, 'SACK$run'), onDesktop);
    });

    test('a quiet pass downloads nothing', () async {
      await desktop.parties.create(
        CreatePartyRequest(name: 'Quiet $run', mobile: _phone()),
      );
      await bothSync();
      await Future<void>.delayed(const Duration(seconds: 1));
      var state = const SyncState(connectivity: SyncConnectivityStatus.online);
      final result = await mobile.coordinator.orchestrate(
        currentState: state,
        emit: (update) => state = update(state),
      );
      expect(
        result.downloadedCount,
        0,
        reason: 'would re-render the UI: ${state.changedEntities}',
      );
    });
  });
}
