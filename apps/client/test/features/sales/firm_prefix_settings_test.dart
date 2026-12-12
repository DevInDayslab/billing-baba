import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:billing_baba/features/sales/application/firm_prefix_settings.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:billing_baba/features/sales/repositories/sale_invoice_settings_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStorage extends StorageService {
  final values = <String, String>{};

  @override
  String? read(String key) => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

const _type = SaleTransactionPrefixType.sale;

SaleInvoiceSettings _withPrefix(SaleInvoiceSettings s, String prefix) =>
    s.copyWith(
      transactionPrefixes: {...s.transactionPrefixes, _type: prefix},
    );

void main() {
  setUpAll(() => dotenv.loadFromString(envString: 'FILE_LOGGING=false'));

  late _MemoryStorage storage;
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() async {
    storage = _MemoryStorage();
    db = AppDatabase(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        storageServiceProvider.overrideWith((ref) async => storage),
        appDatabaseProvider.overrideWithValue(db),
      ],
    );
    // `other` has been downloaded to this device; `unsynced` never was.
    await SyncMetadataStore(
      storage,
    ).setBootstrappedAtFor('other', DateTime.utc(2026));
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<SaleInvoiceSettings?> load(String firmId) {
    container.listen(firmPrefixSettingsProvider(firmId), (_, _) {});
    return container.read(firmPrefixSettingsProvider(firmId).future);
  }

  test("a change is saved and queued under the chosen firm", () async {
    await load('other');

    await updateFirmPrefixSettings(
      container,
      'other',
      (s) => _withPrefix(s, 'OTH'),
    );

    expect((await load('other'))!.prefixFor(_type), 'OTH');
    expect(storage.values.keys.where((k) => k.contains('open')), isEmpty);
    final jobs = await container
        .read(syncQueueProvider)
        .listUnresolved(businessId: 'other');
    expect(jobs, hasLength(1));
    expect(
      await container
          .read(syncQueueProvider)
          .listUnresolved(businessId: 'open'),
      isEmpty,
    );
  });

  test('saving an unchanged value queues nothing', () async {
    final settings = (await load('other'))!;

    await updateFirmPrefixSettings(
      container,
      'other',
      (s) => _withPrefix(s, settings.prefixFor(_type)),
    );

    expect(
      await container
          .read(syncQueueProvider)
          .listUnresolved(businessId: 'other'),
      isEmpty,
    );
  });

  test("choosing 'None' as a prefix survives a reload", () async {
    await load('other');

    await updateFirmPrefixSettings(
      container,
      'other',
      (s) => _withPrefix(s, ''),
    );

    expect((await load('other'))!.prefixFor(_type), '');
  });

  test('a firm this device never downloaded cannot be edited', () async {
    expect(await load('unsynced'), isNull);

    await updateFirmPrefixSettings(
      container,
      'unsynced',
      (s) => _withPrefix(s, 'BAD'),
    );

    expect(
      storage.read(SaleInvoiceSettingsRepository.storageKey('unsynced')),
      isNull,
    );
  });

  testWidgets('choosing a firm shows and edits that firm only', (tester) async {
    storage.values[SaleInvoiceSettingsRepository.storageKey('other')] =
        '{"transactionPrefixes":{"sale":"OTH"}}';
    final currentEdits = <SaleInvoiceSettings>[];
    final current = _withPrefix(
      SaleInvoiceSettings.defaults(firmId: 'open'),
      'CUR',
    );
    late FirmPrefixSelection selection;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: FirmPrefixScope(
            currentFirmId: 'open',
            currentSettings: current,
            onUpdateCurrent: (update) async =>
                currentEdits.add(update(current)),
            builder: (context, value) {
              selection = value;
              return Text(value.settings?.prefixFor(_type) ?? 'none');
            },
          ),
        ),
      ),
    );
    expect(find.text('CUR'), findsOneWidget);

    selection.select('other');
    await tester.pumpAndSettle();
    expect(find.text('OTH'), findsOneWidget);

    await tester.runAsync(
      () => selection.update((s) => _withPrefix(s, 'NEW')),
    );
    await tester.pumpAndSettle();
    expect(find.text('NEW'), findsOneWidget);
    expect(currentEdits, isEmpty);

    selection.select('open');
    await tester.pumpAndSettle();
    await selection.update((s) => _withPrefix(s, 'CUR2'));
    expect(currentEdits.single.prefixFor(_type), 'CUR2');
  });
}
