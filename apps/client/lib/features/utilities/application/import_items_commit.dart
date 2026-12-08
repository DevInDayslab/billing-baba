import 'package:billing_baba/core/network/api_validation_exception.dart';
import 'package:billing_baba/features/inventory/application/inventory_error_mapper.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';

/// Creates every importable row in the open business, one by one.
///
/// A failing row is recorded and skipped; the rest still import.
/// [onProgress] is called after each row.
Future<ImportItemsResult?> commitImportItemRows(
  InventoryItems itemsNotifier,
  List<ImportItemPreviewRow> rows, {
  void Function(int completed, int total)? onProgress,
}) async {
  final rowsToImport = rows.where((row) => row.canImport).toList();
  if (rowsToImport.isEmpty) return null;

  var successCount = 0;
  var failedCount = 0;
  final errors = <String>[];

  for (final row in rowsToImport) {
    try {
      final form = row.importForm;
      if (form == null) {
        throw const InventoryException('Item data is incomplete.');
      }
      await itemsNotifier.addItemFromForm(form);
      successCount++;
    } on ApiValidationException catch (error) {
      failedCount++;
      errors.add(
        '${row.itemName}: ${error.fieldErrors['name'] ?? error.message}',
      );
    } on InventoryException catch (error) {
      failedCount++;
      errors.add('${row.itemName}: ${error.message}');
    } on Object catch (error) {
      failedCount++;
      errors.add('${row.itemName}: ${InventoryErrorMapper.messageFor(error)}');
    }
    onProgress?.call(successCount + failedCount, rowsToImport.length);
  }

  return ImportItemsResult(
    successCount: successCount,
    failedCount: failedCount,
    skippedCount: rows.length - rowsToImport.length,
    errors: errors,
  );
}
