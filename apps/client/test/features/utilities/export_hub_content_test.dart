import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/backup/application/backup_service.dart';
import 'package:billing_baba/features/backup/data/backup_exporter.dart';
import 'package:billing_baba/features/export/models/export_sheet.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:billing_baba/features/utilities/application/export_hub_sheets.dart';
import 'package:billing_baba/features/utilities/data/export_hub_remote_data_source.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/export_hub_content.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSource extends ExportHubRemoteDataSource {
  _FakeSource() : super(Dio());

  List<String>? types;
  ExportDateRange? range;

  @override
  Future<List<ExportSheet>> fetchSheets(
    List<String> types,
    ExportDateRange range,
  ) async {
    this.types = types;
    this.range = range;
    return const [ExportSheet(name: 'Sales', columns: [], rows: [])];
  }

  @override
  Future<TallyExportResult> fetchTally(ExportDateRange range) async {
    this.range = range;
    return const TallyExportResult(
      fileName: 'Tally_Test.xml',
      xml: '<ENVELOPE/>',
      ledgers: 12,
      stockItems: 3,
      vouchers: {'Sales': 4, 'Receipt': 1},
      warnings: ['2 items have no HSN/SAC code'],
    );
  }
}

class _FailingBackupService extends Fake implements BackupService {
  int exports = 0;

  @override
  Future<BackupExportResult> exportBackup() async {
    exports++;
    throw StateError('Open a business before exporting a backup');
  }
}

Future<void> _pump(
  WidgetTester tester,
  _FakeSource source, {
  _FailingBackupService? backup,
}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        exportHubRemoteDataSourceProvider.overrideWith((ref) async => source),
        lastLocalBackupAtProvider.overrideWith((ref) async => null),
        backupServiceProvider.overrideWith(
          (ref) async => backup ?? _FailingBackupService(),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: ExportHubContent()),
      ),
    ),
  );
}

Dio _dioReplying(Object body, List<RequestOptions> seen) {
  return Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          seen.add(options);
          handler.resolve(
            Response(requestOptions: options, statusCode: 200, data: body),
          );
        },
      ),
    );
}

void main() {
  group('ExportHubRemoteDataSource', () {
    test('asks for the sheet types and dates, and unwraps data', () async {
      final seen = <RequestOptions>[];
      final source = ExportHubRemoteDataSource(
        _dioReplying(<String, dynamic>{
          'data': {
            'sheets': [
              {'name': 'Loans', 'columns': <Object>[], 'rows': <Object>[]},
            ],
          },
        }, seen),
      );

      final sheets = await source.fetchSheets(
        ['loans', 'bank_cash'],
        (from: DateTime(2026, 4), to: null),
      );

      expect(seen.single.path, '/api/v1/exports/sheets');
      expect(seen.single.queryParameters, {
        'types': 'loans,bank_cash',
        'from': '2026-04-01',
      });
      expect(sheets.single.name, 'Loans');
    });
  });

  group('ExportHubContent', () {
    testWidgets('shows everything that can be exported', (tester) async {
      await _pump(tester, _FakeSource());

      for (final label in [
        'TallyPrime',
        'Everything',
        'Parties',
        'Items',
        'Services',
        'Categories',
        'Brands',
        'Units',
        'Sales',
        'Purchases',
        'Payments',
        'Expenses',
        'Other income',
        'Bank & cash',
        'Loans',
        'Stock summary',
        'GST reports',
        'All reports',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });

    testWidgets('offers a full backup file alongside the exports', (
      tester,
    ) async {
      await _pump(tester, _FakeSource());
      await tester.pump();

      expect(find.text('Full backup'), findsOneWidget);
      expect(find.text('.biba'), findsOneWidget);
      expect(find.text('Not backed up yet'), findsOneWidget);
      expect(find.text('Restore or schedule'), findsOneWidget);
    });

    testWidgets('Save backup writes through the backup service', (
      tester,
    ) async {
      final backup = _FailingBackupService();
      await _pump(tester, _FakeSource(), backup: backup);

      await tester.tap(find.text('Save backup'));
      await tester.pumpAndSettle();

      expect(backup.exports, 1);
      expect(find.textContaining('Could not save the backup'), findsOneWidget);
    });

    testWidgets('periods that are not selected stay readable', (tester) async {
      await _pump(tester, _FakeSource());

      final label = tester.widget<RichText>(
        find.descendant(
          of: find.text('Last month'),
          matching: find.byType(RichText),
        ),
      );

      // Dark text on the light chip.
      expect(label.text.style!.color!.computeLuminance(), lessThan(0.3));
    });

    testWidgets('fits a phone screen, review included', (tester) async {
      await _pump(tester, _FakeSource());
      tester.view.physicalSize = const Size(360, 740);
      await tester.pump();

      await tester.ensureVisible(find.text('TallyPrime'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TallyPrime'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Save file'), findsOneWidget);
    });

    testWidgets('Tally shows what is in the file before saving', (
      tester,
    ) async {
      final source = _FakeSource();
      await _pump(tester, source);

      await tester.tap(find.text('All time'));
      await tester.pump();
      await tester.tap(find.text('TallyPrime'));
      await tester.pumpAndSettle();

      expect(source.range, (from: null, to: null));
      expect(find.text('5 vouchers'), findsOneWidget);
      expect(find.text('12 ledgers'), findsOneWidget);
      expect(find.text('3 stock items'), findsOneWidget);
      expect(find.text('2 items have no HSN/SAC code'), findsOneWidget);
      expect(find.text('Save file'), findsOneWidget);
    });

    testWidgets('an empty period says so instead of saving a blank file', (
      tester,
    ) async {
      final source = _FakeSource();
      await _pump(tester, source);

      await tester.tap(find.text('Sales'));
      await tester.pumpAndSettle();

      expect(source.types, [
        'sales',
        'sale_returns',
        'estimates',
        'sale_orders',
        'delivery_challans',
      ]);
      expect(source.range!.from, isNotNull);
      expect(find.text('Nothing to export for this period.'), findsOneWidget);
    });
  });
}
