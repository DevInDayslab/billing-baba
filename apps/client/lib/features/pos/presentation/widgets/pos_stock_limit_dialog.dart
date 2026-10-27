import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/data/models/item_recommendations_dto.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_alternatives_dialog_section.dart';
import 'package:billing_baba/features/pos/application/pos_cart_provider.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:billing_baba/features/pos/presentation/widgets/pos_item_from_recommendation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Full-screen-style dialog (same pattern as the out-of-stock dialog) when the
/// user hits available stock while adding or increasing quantity.
class PosStockLimitDialog extends ConsumerWidget {
  const PosStockLimitDialog({
    required this.itemId,
    required this.itemName,
    required this.availableStock,
    required this.quantityInBill,
    required this.onSelectAlternative,
    required this.onContinueAnyway,
    super.key,
  });

  final String itemId;
  final String itemName;
  final int availableStock;
  final int quantityInBill;
  final Future<void> Function(RecommendedItemDto) onSelectAlternative;
  final Future<void> Function() onContinueAnyway;

  String get _warningMessage {
    final atLimit =
        quantityInBill >= availableStock && availableStock > 0;
    if (atLimit) {
      final inBill = quantityInBill == 1
          ? 'it is already in this bill'
          : '$quantityInBill are already in this bill';
      return 'Only $availableStock available for $itemName, and $inBill.';
    }
    return 'Only $availableStock available for $itemName.';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 700),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3E0),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      LucideIcons.package,
                      size: 24,
                      color: Color(0xFFF57C00),
                    ),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Text(
                      'Stock limit reached',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(LucideIcons.x, size: 20),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3E0),
                        border: Border.all(color: const Color(0xFFFFB74D)),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            LucideIcons.alertCircle,
                            size: 20,
                            color: Color(0xFFF57C00),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '$_warningMessage You can pick an alternative below '
                              'or continue anyway to add more than available stock.',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                height: 1.45,
                                color: Color(0xFFE65100),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    ItemAlternativesDialogSection(
                      itemId: itemId,
                      onSelectAlternative: onSelectAlternative,
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () async {
                      await onContinueAnyway();
                      if (context.mounted) Navigator.of(context).pop(true);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                    ),
                    child: const Text('Continue anyway'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Returns true if the user chose to continue anyway.
Future<bool> confirmPosStockOverride(
  BuildContext context, {
  required String itemId,
  required String itemName,
  required int availableStock,
  required int quantityInBill,
  required PosItem referenceItem,
  Future<void> Function(RecommendedItemDto)? onSelectAlternative,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => PosStockLimitDialog(
      itemId: itemId,
      itemName: itemName,
      availableStock: availableStock,
      quantityInBill: quantityInBill,
      onSelectAlternative: (alternative) async {
        await onSelectAlternative?.call(alternative);
      },
      onContinueAnyway: () async {},
    ),
  );
  return result ?? false;
}

Future<void> tryAddPosCartItem({
  required BuildContext context,
  required WidgetRef ref,
  required String sessionKey,
  required PosItem item,
  VoidCallback? onAdded,
}) async {
  final notifier = ref.read(posCartProvider(sessionKey: sessionKey).notifier);
  final live = notifier.resolveLiveItem(item);

  if (live.isOutOfStock) {
    return;
  }

  if (!notifier.isBlockedFromAddingOne(live)) {
    notifier.addItem(live);
    onAdded?.call();
    return;
  }

  final inCart = notifier.cartQuantityFor(live.id);
  if (!context.mounted) return;
  final confirmed = await confirmPosStockOverride(
    context,
    itemId: live.id,
    itemName: live.name,
    availableStock: live.stock,
    quantityInBill: inCart,
    referenceItem: live,
    onSelectAlternative: (alternative) async {
      notifier.addItem(
        posItemFromRecommendation(alternative, reference: live),
      );
      onAdded?.call();
    },
  );
  if (!confirmed || !context.mounted) return;
  notifier.addItem(live, allowInsufficientStock: true);
  onAdded?.call();
}

Future<void> tryApplyPosCartQuantity({
  required BuildContext context,
  required WidgetRef ref,
  required String sessionKey,
  required String itemId,
  required int targetQty,
}) async {
  final notifier = ref.read(posCartProvider(sessionKey: sessionKey).notifier);
  if (!notifier.isBlockedQuantity(itemId, targetQty)) {
    notifier.updateQuantity(itemId, targetQty);
    return;
  }

  final cart = ref.read(posCartProvider(sessionKey: sessionKey));
  final cartItem = cart.items.where((c) => c.item.id == itemId).firstOrNull;
  if (cartItem == null) return;

  final live = notifier.resolveLiveItem(cartItem.item);
  if (!context.mounted) return;
  final confirmed = await confirmPosStockOverride(
    context,
    itemId: live.id,
    itemName: live.name,
    availableStock: live.stock,
    quantityInBill: cartItem.quantity,
    referenceItem: live,
    onSelectAlternative: (alternative) async {
      notifier.addItem(
        posItemFromRecommendation(alternative, reference: live),
      );
    },
  );
  if (!confirmed || !context.mounted) return;
  notifier.updateQuantity(
    itemId,
    targetQty,
    allowInsufficientStock: true,
  );
}
