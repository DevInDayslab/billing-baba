import 'package:billing_baba/core/network/api_validation_exception.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/inventory/application/inventory_error_mapper.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_units_provider.dart';
import 'package:billing_baba/features/utilities/application/import_items_business_reader.dart';
import 'package:billing_baba/features/utilities/application/import_items_commit.dart';
import 'package:billing_baba/features/utilities/application/import_items_from_business_mapper.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_business_shell.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_result_dialog.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_select_dialog.dart';
import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop flow: pick another business, unlock it, choose items, import.
class ImportItemsFromBusinessContent extends ConsumerWidget {
  const ImportItemsFromBusinessContent({required this.onBack, super.key});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ImportFromBusinessShell(
      title: 'Import Items From Another Business',
      onBack: onBack,
      errorMessage: (error) => switch (error) {
        ApiValidationException() => error.message,
        InventoryException() => error.message,
        _ => null,
      },
      run: (context, entry, setStatus) =>
          _run(context, ref, entry, setStatus),
    );
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    CompanyListEntry entry,
    ImportStatusSetter setStatus,
  ) async {
    setStatus('Reading items from ${entry.name}...');
    // Reads this device's local copy of the business: no session switch.
    final source = await readItemsFromBusiness(context, ref, entry: entry);
    if (!context.mounted || source == null) return;

    if (source.items.isEmpty) {
      DesktopAppToast.show(
        context: context,
        message:
            'No items found for ${entry.name} on this device. If it is a '
            'business you have not opened here yet, open it once so it syncs.',
        variant: DesktopToastVariant.info,
      );
      return;
    }

    await ref.read(inventoryItemsProvider.future);
    final existing = ref.read(inventoryItemListProvider);
    // Same unit loading as the Excel import: clear any leftover search first.
    ref.read(unitBackendSearchProvider.notifier).query = '';
    await ref.read(inventoryUnitsProvider.notifier).refresh(searchQuery: '');
    final units = await ref.read(inventoryUnitsProvider.future);
    if (!context.mounted) return;

    setStatus(null);
    final rows = await showImportSelectDialog<ImportItemPreviewRow>(
      context,
      title: 'Select items from ${entry.name}',
      optionLabel: 'Import stock quantity',
      searchHint: 'Search by item name',
      buildEntries: ({required option}) => [
        for (final row in buildBusinessItemImportRows(
          source: source,
          existingItems: existing,
          units: units,
          includeStock: option,
        ))
          _entryFor(row),
      ],
    );
    if (!context.mounted || rows == null || rows.isEmpty) return;

    setStatus('Importing items...', progress: 0);
    final result = await commitImportItemRows(
      ref.read(inventoryItemsProvider.notifier),
      rows,
      onProgress: (completed, total) =>
          setStatus('Importing items...', progress: completed / total),
    );
    if (!context.mounted || result == null) return;

    setStatus(null);
    await showImportResultDialog(
      context,
      successCount: result.successCount,
      failedCount: result.failedCount,
      errors: result.errors,
      noun: 'item',
      pluralNoun: 'items',
    );
    if (context.mounted && result.successCount > 0) onBack();
  }

  ImportSelectEntry<ImportItemPreviewRow> _entryFor(ImportItemPreviewRow row) {
    final valid = row.status == ImportRowStatus.valid;
    final quantity = double.tryParse(row.openingQty) ?? 0;
    final details = '${row.typeLabel} • Sale ${row.salePrice} • '
        'Unit ${row.unit}';
    return ImportSelectEntry(
      key: row.sheetRowNumber,
      payload: row.copyWith(isSelected: true),
      title: row.itemName,
      subtitle: valid
          ? (row.issueMessage == null
                ? details
                : '$details • ${row.issueMessage}')
          : row.issueMessage ?? '',
      selectable: valid,
      trailingText: quantity > 0 ? 'Qty ${row.openingQty}' : null,
    );
  }
}
