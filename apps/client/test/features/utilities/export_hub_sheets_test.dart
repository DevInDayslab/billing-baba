import 'package:billing_baba/features/export/application/export_service.dart';
import 'package:billing_baba/features/export/models/export_column.dart';
import 'package:billing_baba/features/export/models/export_request.dart';
import 'package:billing_baba/features/export/models/export_sheet.dart';
import 'package:billing_baba/features/inventory/models/brand_model.dart';
import 'package:billing_baba/features/inventory/models/category_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/utilities/application/export_hub_sheets.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_parser.dart';
import 'package:billing_baba/features/utilities/application/import_parties_excel_parser.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> _xlsx(ExportSheet sheet) => ExportService()
    .generate(ExportRequest.xlsxSingle(sheet: sheet, filenameBase: 'x'))
    .bytes;

void main() {
  group('exportPeriodRange', () {
    final today = DateTime(2026, 2, 10);

    test('this month runs from the 1st to today', () {
      expect(exportPeriodRange(ExportPeriod.thisMonth, today), (
        from: DateTime(2026, 2),
        to: today,
      ));
    });

    test('last month covers the whole previous month', () {
      expect(exportPeriodRange(ExportPeriod.lastMonth, DateTime(2026, 1, 5)), (
        from: DateTime(2025, 12),
        to: DateTime(2025, 12, 31),
      ));
    });

    test('financial year starts on 1 April, also from January to March', () {
      expect(
        exportPeriodRange(ExportPeriod.thisFinancialYear, today).from,
        DateTime(2025, 4),
      );
      expect(
        exportPeriodRange(
          ExportPeriod.thisFinancialYear,
          DateTime(2026, 4, 1),
        ).from,
        DateTime(2026, 4),
      );
    });

    test('all time sends no dates to the server', () {
      final range = exportPeriodRange(ExportPeriod.allTime, today);
      expect(exportRangeQuery(range), isEmpty);
    });

    test('dates are sent as YYYY-MM-DD', () {
      expect(
        exportRangeQuery((from: DateTime(2026, 4), to: DateTime(2026, 4, 9))),
        {'from': '2026-04-01', 'to': '2026-04-09'},
      );
    });
  });

  group('ExportHubSheets.fromServer', () {
    test('keeps numbers as numbers and turns dates into real dates', () {
      final sheets = ExportHubSheets.fromServer([
        {
          'name': 'Sales',
          'columns': [
            {'header': 'Date', 'type': 'date'},
            {'header': 'Number', 'type': 'text'},
            {'header': 'Total', 'type': 'currency'},
          ],
          'rows': [
            ['2026-04-09', 'INV-1', 1180.5],
            [null, null, 0],
          ],
        },
      ]);

      expect(sheets.single.name, 'Sales');
      expect(sheets.single.columns[2].type, ExportCellType.currency);
      expect(sheets.single.rows[0].cells, [
        DateTime(2026, 4, 9),
        'INV-1',
        1180.5,
      ]);
      expect(sheets.single.rows[1].cells, [null, null, 0]);
    });
  });

  group('sheets can be imported back', () {
    test('parties', () {
      final sheet = ExportHubSheets.parties(const [
        PartyModel(
          id: '2',
          name: 'ZED TRADERS',
          phone: '',
          partyType: 'supplier',
          balance: 700,
          openingBalance: -250.5,
        ),
        PartyModel(
          id: '1',
          name: 'ACME',
          phone: '+91 9876543210',
          email: 'a@acme.in',
          gstin: '27AABCU9603R1ZM',
          state: 'Maharashtra',
          partyGroup: 'Retail',
          balance: 5200,
          openingBalance: 5000,
        ),
      ]);

      final rows = ImportPartiesExcelParser.parse(_xlsx(sheet));

      expect(rows.map((r) => r.partyName), ['ACME', 'ZED TRADERS']);
      expect(rows.first.mobile, '9876543210');
      expect(rows.first.partyType, 'customer');
      expect(rows.first.email, 'a@acme.in');
      expect(rows.first.gstin, '27AABCU9603R1ZM');
      expect(rows.first.state, 'Maharashtra');
      expect(rows.first.partyGroup, 'Retail');
      expect(rows.first.openingBalance, '5000');
      expect(rows.last.partyType, 'supplier');
      expect(rows.last.openingBalance, '-250.5');
      expect(sheet.columns.last.header, 'Current Balance');
      expect(sheet.rows.first.cells.last, 5200);
    });

    test('services leave products out', () {
      final sheet = ExportHubSheets.services(const [
        InventoryItem(id: '1', name: 'Rice', type: ItemType.product),
        InventoryItem(
          id: '2',
          name: 'Repair',
          type: ItemType.service,
          salePrice: 500,
          defaultTaxRate: 18,
          baseUnitShortName: 'NOS',
          hsnCode: '9987',
        ),
      ]);

      final rows = ImportItemsExcelParser.parse(
        _xlsx(sheet),
        servicesOnly: true,
      );

      expect(rows.single.itemName, 'Repair');
      expect(rows.single.salePrice, '500');
      expect(rows.single.purchasePrice, '');
      expect(rows.single.taxRate, '18');
      expect(rows.single.unit, 'NOS');
      expect(rows.single.hsnSac, '9987');
    });

    test('units, categories and brands use the import columns', () {
      final units = ExportHubSheets.units(const [
        InventoryUnit(id: '1', fullName: 'Kilograms', shortName: 'KG'),
      ]);
      final categories = ExportHubSheets.categories(const [
        InventoryCategory(id: '1', name: 'Grocery'),
        InventoryCategory(id: '', name: 'Uncategorized', isUncategorized: true),
      ]);
      final brands = ExportHubSheets.brands(const [
        BrandModel(id: '1', name: 'Acme'),
        BrandModel(id: '', name: 'Unbranded', isUnbranded: true),
      ]);

      expect(units.columns.map((c) => c.header), ['Unit Name*', 'Short Name*']);
      expect(units.rows.single.cells, ['Kilograms', 'KG']);
      expect(categories.columns.single.header, 'Category Name*');
      expect(categories.rows.single.cells, ['Grocery']);
      expect(brands.columns.single.header, 'Brand Name*');
      expect(brands.rows.single.cells, ['Acme']);
    });
  });

  group('TallyExportResult', () {
    test('reads the server reply and counts vouchers', () {
      final result = TallyExportResult.fromJson({
        'file_name': 'Tally_Test.xml',
        'xml': '<ENVELOPE/>',
        'ledgers': 12,
        'stock_items': 3,
        'vouchers': {'Sales': 4, 'Credit Note': 1},
        'warnings': ['Missing HSN'],
      });

      expect(result.fileName, 'Tally_Test.xml');
      expect(result.voucherCount, 5);
      expect(result.vouchers['Credit Note'], 1);
      expect(result.warnings, ['Missing HSN']);
    });
  });
}
