import 'package:billing_baba/core/network/api_validation_exception.dart';
import 'package:billing_baba/features/inventory/application/inventory_error_mapper.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_units_provider.dart';
import 'package:billing_baba/features/utilities/application/import_from_vyapar_mapper.dart';
import 'package:billing_baba/features/utilities/application/import_items_commit.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_business_shell.dart'
    show ImportStatusSetter;
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_vyapar_shell.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_result_dialog.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_select_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop flow: pick a Vyapar backup, choose items, import.
class ImportItemsFromVyaparContent extends ConsumerWidget {
  const ImportItemsFromVyaparContent({required this.onBack, super.key});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ImportFromVyaparShell(
      title: 'Import Items From Vyapar',
      noun: 'items',
      countOf: (backup) => backup.items.length,
      skippedOf: (backup) => backup.skippedItems,
      onBack: onBack,
      errorMessage: (error) => switch (error) {
        ApiValidationException() => error.message,
        InventoryException() => error.message,
        _ => null,
      },
      run: (context, backup, setStatus) =>
          _run(context, ref, backup, setStatus),
    );
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    VyaparBackup backup,
    ImportStatusSetter setStatus,
  ) async {
    setStatus('Checking your items...');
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
      title: 'Select items to import',
      optionLabel: 'Import stock in hand as opening stock',
      searchHint: 'Search by item name',
      initialOption: true,
      buildEntries: ({required option}) => [
        for (final row in buildVyaparItemImportRows(
          backup: backup,
          existingItems: existing,
          units: units,
          includeStock: option,
          asOf: backup.savedAt,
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
    final details =
        '${row.typeLabel} • Sale ${row.salePrice} • Unit ${row.unit}';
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
