import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_categories_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/pos/application/pos_cart_provider.dart';
import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/application/pos_catalog.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:billing_baba/features/pos/presentation/mobile/widgets/pos_item_card.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_empty_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class PosCatalogBody extends ConsumerWidget {
  const PosCatalogBody({
    required this.items,
    required this.searchQuery,
    super.key,
  });

  final List<PosItem> items;
  final String searchQuery;

  Future<void> _onRefresh(WidgetRef ref) async {
    await Future.wait([
      ref.read(inventoryItemsProvider.notifier).refresh(),
      ref.read(inventoryCategoriesProvider.notifier).refresh(),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartState = ref.watch(posCartProvider());
    final displayItems = sortPosCatalogAlphabetically(items);

    if (displayItems.isEmpty) {
      final hasSearch = searchQuery.trim().isNotEmpty;
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => _onRefresh(ref),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: MobileEmptyState(
                title: hasSearch ? 'No matching items' : 'No items yet',
                message: hasSearch
                    ? 'Try a different search term or category.'
                    : 'Add inventory items to start selling from POS.',
                icon: hasSearch ? LucideIcons.searchX : LucideIcons.package,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () => _onRefresh(ref),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: AppSpacing.md,
                crossAxisSpacing: AppSpacing.md,
                childAspectRatio: 0.58,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final item = displayItems[index];
                  return PosItemCard(
                    item: item,
                    cartQty: _cartQuantityFor(item.id, cartState),
                  );
                },
                childCount: displayItems.length,
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.lg)),
        ],
      ),
    );
  }
}

int _cartQuantityFor(String itemId, PosCartState cartState) {
  return cartState.items
      .where((cartItem) => cartItem.item.id == itemId)
      .fold<int>(0, (sum, cartItem) => sum + cartItem.quantity);
}
