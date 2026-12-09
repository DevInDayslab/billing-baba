import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_service.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Handles the "What do you sell?" change. When narrowing to products-only or
/// services-only and items of the other type exist, asks the user to convert
/// them (Vyapar behaviour). Returns true when the scope change may be saved.
Future<bool> confirmItemTypeScopeChange({
  required BuildContext context,
  required WidgetRef ref,
  required ItemTypeScope from,
  required ItemTypeScope to,
}) async {
  if (from == to || to == ItemTypeScope.productsAndServices) return true;

  final toServices = to == ItemTypeScope.servicesOnly;
  final source = toServices ? ItemType.product : ItemType.service;
  final target = toServices ? ItemType.service : ItemType.product;
  final sourcePlural = toServices ? 'products' : 'services';
  final targetPlural = toServices ? 'services' : 'products';

  final service = await ref.read(inventoryServiceProvider.future);
  int count;
  try {
    count = await service.countItemsOfType(source);
  } on Object {
    count = 0;
  }
  if (count == 0 || !context.mounted) return true;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
      title: Text(
        'Update Item Type',
        style: AppTypography.inter(
          fontSize: AppTypography.titleMediumSize,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: Colors.orange,
              size: 32,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Would you like to convert all your $sourcePlural into '
                    '$targetPlural?',
                    style: AppTypography.inter(
                      fontSize: AppTypography.bodyMediumSize,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'We have found $count $sourcePlural in your items which '
                    'need to be converted to $targetPlural to proceed '
                    'further.',
                    style: AppTypography.inter(
                      fontSize: AppTypography.bodyMediumSize,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Confirm'),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;

  try {
    await service.convertAllItemsType(from: source, to: target);
    return true;
  } on Object catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Could not convert items: $error')),
      );
    }
    return false;
  }
}
