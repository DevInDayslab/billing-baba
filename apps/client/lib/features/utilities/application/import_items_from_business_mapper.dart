import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/utils/item_tax_rate.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_parser.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_service.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';

/// Plain data read from another business on this device.
class SourceItemsSnapshot {
  const SourceItemsSnapshot({required this.items});

  final List<InventoryItem> items;
}

/// Builds import preview rows for items copied from another business.
///
/// Reuses the Excel flow's name-duplicate and unit matching, then fills in the
/// extra fields a business-to-business copy can carry (MRP, description, tax
/// rate). Stock is only carried over when [includeStock] is true; otherwise
/// every opening quantity is 0. Categories, brands, images, tier prices,
/// suppliers and BOMs are not copied.
List<ImportItemPreviewRow> buildBusinessItemImportRows({
  required SourceItemsSnapshot source,
  required List<InventoryItem> existingItems,
  required List<InventoryUnit> units,
  required bool includeStock,
}) {
  final parsed = <ParsedImportExcelRow>[
    for (var i = 0; i < source.items.length; i++)
      ParsedImportExcelRow(
        sheetRowNumber: i + 1,
        itemName: source.items[i].name.trim(),
        type: source.items[i].type == ItemType.service ? 'service' : 'product',
        salePrice: _amount(source.items[i].salePrice),
        purchasePrice: _amount(source.items[i].purchasePrice),
        taxRate: _amount(source.items[i].defaultTaxRate),
        unit: source.items[i].baseUnitShortName ?? '',
        hsnSac: source.items[i].hsnCode ?? '',
        openingQty: includeStock
            ? _amount(_positive(source.items[i].quantity))
            : '',
      ),
  ];

  final rows = ImportItemsExcelService.buildPreviewRows(
    parsedRows: parsed,
    existingItems: existingItems,
    units: units,
  );

  return [
    for (final row in rows)
      row.importForm == null
          ? row
          : row.copyWith(
              importForm: row.importForm!.copyWith(
                mrp: source.items[row.sheetRowNumber - 1].mrp ?? 0,
                description:
                    source.items[row.sheetRowNumber - 1].description ?? '',
                taxRate: ItemTaxRate.labelForPercent(
                  source.items[row.sheetRowNumber - 1].defaultTaxRate,
                ),
              ),
            ),
  ];
}

double? _positive(double? value) => value == null || value < 0 ? null : value;

String _amount(double? value) => value == null ? '' : value.toString();
