import 'package:billing_baba/features/export/models/export_column.dart';
import 'package:billing_baba/features/export/models/export_row.dart';
import 'package:billing_baba/features/export/models/export_sheet.dart';
import 'package:billing_baba/features/inventory/models/brand_model.dart';
import 'package:billing_baba/features/inventory/models/category_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_parser.dart';
import 'package:billing_baba/features/utilities/application/import_parties_excel_parser.dart';

/// The dates an export covers, both included. Null means open-ended.
typedef ExportDateRange = ({DateTime? from, DateTime? to});

enum ExportPeriod {
  thisMonth('This month'),
  lastMonth('Last month'),
  thisFinancialYear('This financial year'),
  allTime('All time'),
  custom('Custom');

  const ExportPeriod(this.label);

  final String label;
}

/// Dates for [period]. [ExportPeriod.custom] dates come from the date picker,
/// so it is open-ended here.
ExportDateRange exportPeriodRange(ExportPeriod period, DateTime today) {
  final day = DateTime(today.year, today.month, today.day);
  return switch (period) {
    ExportPeriod.thisMonth => (from: DateTime(day.year, day.month), to: day),
    ExportPeriod.lastMonth => (
      from: DateTime(day.year, day.month - 1),
      to: DateTime(day.year, day.month, 0),
    ),
    ExportPeriod.thisFinancialYear => (
      from: DateTime(day.month >= 4 ? day.year : day.year - 1, 4),
      to: day,
    ),
    ExportPeriod.allTime || ExportPeriod.custom => (from: null, to: null),
  };
}

/// Query parameters the export endpoints read.
Map<String, String> exportRangeQuery(ExportDateRange range) {
  String format(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  return {
    if (range.from != null) 'from': format(range.from!),
    if (range.to != null) 'to': format(range.to!),
  };
}

/// The Tally file built by the server, with what went into it.
class TallyExportResult {
  const TallyExportResult({
    required this.fileName,
    required this.xml,
    required this.ledgers,
    required this.stockItems,
    required this.vouchers,
    required this.warnings,
  });

  factory TallyExportResult.fromJson(Map<String, dynamic> json) {
    return TallyExportResult(
      fileName: json['file_name'] as String,
      xml: json['xml'] as String,
      ledgers: (json['ledgers'] as num).toInt(),
      stockItems: (json['stock_items'] as num).toInt(),
      vouchers: {
        for (final entry in (json['vouchers'] as Map).entries)
          entry.key as String: (entry.value as num).toInt(),
      },
      warnings: [for (final w in json['warnings'] as List) w as String],
    );
  }

  final String fileName;
  final String xml;
  final int ledgers;
  final int stockItems;

  /// Count of vouchers by Tally voucher type.
  final Map<String, int> vouchers;
  final List<String> warnings;

  int get voucherCount => vouchers.values.fold(0, (a, b) => a + b);
}

/// Builds the Excel sheets of the export hub. Master sheets use the same
/// columns as import, so an exported file can be edited and imported again.
abstract final class ExportHubSheets {
  /// Sheets as the server sends them.
  static List<ExportSheet> fromServer(List<dynamic> sheets) {
    return [
      for (final sheet in sheets.cast<Map<String, dynamic>>())
        _fromServerSheet(sheet),
    ];
  }

  static ExportSheet _fromServerSheet(Map<String, dynamic> sheet) {
    final columns = [
      for (final column
          in (sheet['columns'] as List).cast<Map<String, dynamic>>())
        ExportColumn(
          header: column['header'] as String,
          type: ExportCellType.values.byName(column['type'] as String),
        ),
    ];
    return ExportSheet(
      name: sheet['name'] as String,
      columns: columns,
      rows: [
        for (final row in (sheet['rows'] as List).cast<List<dynamic>>())
          ExportRow([
            for (var i = 0; i < row.length; i++)
              if (columns[i].type == ExportCellType.date && row[i] is String)
                DateTime.tryParse(row[i] as String) ?? row[i]
              else
                row[i],
          ]),
      ],
    );
  }

  static ExportSheet parties(List<PartyModel> parties) {
    return _sheet(
      'Parties',
      [
        for (final header in ImportPartiesExcelParser.templateHeaders)
          ExportColumn(
            header: header,
            type: header == 'Opening Balance'
                ? ExportCellType.number
                : ExportCellType.text,
          ),
        // Import reads the columns above by position and ignores this one.
        const ExportColumn(
          header: 'Current Balance',
          type: ExportCellType.number,
        ),
      ],
      [
        for (final party in _byName(parties, (p) => p.name))
          [
            party.name,
            PartyModel.normalizePhone(party.phone),
            party.partyType,
            party.email,
            party.gstin,
            party.state,
            party.partyGroup,
            party.openingBalance,
            party.balance,
          ],
      ],
    );
  }

  static ExportSheet services(List<InventoryItem> items) {
    const numeric = {'Sale Price', 'Purchase Price', 'Tax Rate (%)'};
    return _sheet(
      'Services',
      [
        for (final header in ImportItemsExcelParser.serviceTemplateHeaders)
          ExportColumn(
            header: header,
            type: numeric.contains(header)
                ? ExportCellType.number
                : ExportCellType.text,
          ),
      ],
      [
        for (final item in _byName(items, (i) => i.name))
          if (item.type == ItemType.service)
            [
              item.name,
              item.salePrice,
              item.purchasePrice,
              item.defaultTaxRate,
              item.baseUnitShortName ?? '',
              item.hsnCode ?? '',
            ],
      ],
    );
  }

  static ExportSheet units(List<InventoryUnit> units) {
    return ExportSheet.fromStrings(
      name: 'Units',
      headers: const ['Unit Name*', 'Short Name*'],
      rows: [
        for (final unit in _byName(units, (u) => u.fullName))
          [unit.fullName, unit.shortName],
      ],
    );
  }

  static ExportSheet categories(List<InventoryCategory> categories) {
    return ExportSheet.fromStrings(
      name: 'Categories',
      headers: const ['Category Name*'],
      rows: [
        for (final category in _byName(categories, (c) => c.name))
          if (!category.isUncategorized) [category.name],
      ],
    );
  }

  static ExportSheet brands(List<BrandModel> brands) {
    return ExportSheet.fromStrings(
      name: 'Brands',
      headers: const ['Brand Name*'],
      rows: [
        for (final brand in _byName(brands, (b) => b.name))
          if (!brand.isUnbranded) [brand.name],
      ],
    );
  }

  static ExportSheet _sheet(
    String name,
    List<ExportColumn> columns,
    List<List<Object?>> rows,
  ) {
    return ExportSheet(
      name: name,
      columns: columns,
      rows: [for (final row in rows) ExportRow(row)],
    );
  }

  static List<T> _byName<T>(List<T> values, String Function(T) name) {
    return [...values]..sort(
      (a, b) => name(a).toLowerCase().compareTo(name(b).toLowerCase()),
    );
  }
}
