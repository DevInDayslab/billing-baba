import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/sales/application/purchase_unit_price_history_provider.dart';
import 'package:billing_baba/features/sales/application/sale_unit_price_history_provider.dart';
import 'package:billing_baba/features/sales/application/sale_line_item_table_settings_provider.dart';
import 'package:billing_baba/shared/widgets/mobile/forms/mobile_select_spinner_dialog.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_empty_state.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_search_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Result from picking an item and optional quantity/price for a line.
class MobileItemPickResult {
  const MobileItemPickResult({
    required this.item,
    required this.quantity,
    required this.pricePerUnit,
  });

  final InventoryItem item;
  final double quantity;
  final double pricePerUnit;
}

/// Opens a select-spinner style dialog to pick an item (and qty/price).
Future<MobileItemPickResult?> showMobileItemPickerSheet(
  BuildContext context, {
  String title = 'Add item',
  bool isPurchase = false,
}) {
  return showMobileSelectSpinnerDialog<MobileItemPickResult>(
    context: context,
    builder: (context) => MobileItemPickerSheet(
      title: title,
      isPurchase: isPurchase,
    ),
  );
}

class MobileItemPickerSheet extends ConsumerStatefulWidget {
  const MobileItemPickerSheet({
    required this.title,
    this.isPurchase = false,
    super.key,
  });

  final String title;
  final bool isPurchase;

  @override
  ConsumerState<MobileItemPickerSheet> createState() =>
      _MobileItemPickerSheetState();
}

class _MobileItemPickerSheetState extends ConsumerState<MobileItemPickerSheet> {
  String _query = '';
  InventoryItem? _selected;
  final _qtyController = TextEditingController(text: '1');
  final _priceController = TextEditingController();

  @override
  void dispose() {
    _qtyController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  void _selectItem(InventoryItem item) {
    final defaultPrice = widget.isPurchase
        ? (item.purchasePrice ?? 0)
        : (item.salePrice ?? 0);
    setState(() {
      _selected = item;
      _priceController.text = defaultPrice.toStringAsFixed(2);
    });
  }

  void _confirm() {
    final item = _selected;
    if (item == null) return;
    final qty = double.tryParse(_qtyController.text) ?? 0;
    final fallback = widget.isPurchase
        ? (item.purchasePrice ?? 0)
        : (item.salePrice ?? 0);
    final price = double.tryParse(_priceController.text) ?? fallback;
    if (qty <= 0) return;
    Navigator.of(context).pop(
      MobileItemPickResult(
        item: item,
        quantity: qty,
        pricePerUnit: price,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(inventoryItemListProvider);
    final saleTable = ref.watch(saleLineItemTableSettingsProvider);
    final purchaseTable = ref.watch(purchaseLineItemTableSettingsProvider);
    final showPurchasePrice =
        !widget.isPurchase && saleTable.displayPurchasePrice;
    final showLast5Sale = !widget.isPurchase && saleTable.showLast5SalePrice;
    final showLast5Purchase =
        widget.isPurchase && purchaseTable.showLast5PurchasePrice;
    final priceFormat = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MobileSelectSpinnerHeader(
          title: widget.title,
          onClose: () => Navigator.of(context).pop(),
        ),
        if (_selected == null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: MobileSearchField(
              hint: 'Search items',
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: Builder(
              builder: (context) {
                final q = _query.trim().toLowerCase();
                final filtered = items.where((item) {
                  if (q.isEmpty) return true;
                  return item.name.toLowerCase().contains(q) ||
                      (item.barcode?.contains(q) ?? false);
                }).toList();
                if (filtered.isEmpty) {
                  return const MobileEmptyState(
                    title: 'No items found',
                    icon: LucideIcons.package,
                  );
                }
                return ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final listPrice = widget.isPurchase
                        ? (item.purchasePrice ?? 0)
                        : (item.salePrice ?? 0);
                    return ListTile(
                      title: Text(item.name),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(priceFormat.format(listPrice)),
                          if (showPurchasePrice && item.purchasePrice != null)
                            Text(
                              'Purchase: ${priceFormat.format(item.purchasePrice)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          if (showLast5Sale && item.id.isNotEmpty)
                            _LastSalePricesLine(itemId: item.id),
                          if (showLast5Purchase && item.id.isNotEmpty)
                            _LastPurchasePricesLine(itemId: item.id),
                        ],
                      ),
                      isThreeLine:
                          showPurchasePrice ||
                          (showLast5Sale && item.id.isNotEmpty) ||
                          (showLast5Purchase && item.id.isNotEmpty),
                      onTap: () => _selectItem(item),
                    );
                  },
                );
              },
            ),
          ),
        ] else
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _selected!.name,
                    style: AppTypography.inter(
                      fontSize: AppTypography.subtitleSize,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (showPurchasePrice &&
                      _selected!.purchasePrice != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Purchase: ${priceFormat.format(_selected!.purchasePrice)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                  if (showLast5Sale && _selected!.id.isNotEmpty)
                    _LastSalePricesLine(itemId: _selected!.id),
                  if (showLast5Purchase && _selected!.id.isNotEmpty)
                    _LastPurchasePricesLine(itemId: _selected!.id),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _qtyController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Quantity',
                      filled: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _priceController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                    ],
                    decoration: InputDecoration(
                      labelText: widget.isPurchase
                          ? 'Purchase price per unit'
                          : 'Price per unit',
                      filled: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton(
                    onPressed: _confirm,
                    child: const Text('Add line'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton(
                    onPressed: () => setState(() => _selected = null),
                    child: const Text('Choose different item'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _LastSalePricesLine extends ConsumerWidget {
  const _LastSalePricesLine({required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(saleUnitPriceHistoryProvider(itemId));
    return history.when(
      data: (entries) {
        if (entries.isEmpty) return const SizedBox.shrink();
        final prices = entries
            .map(
              (price) => NumberFormat.currency(
                locale: 'en_IN',
                symbol: '₹',
                decimalDigits: 0,
              ).format(price),
            )
            .join(', ');
        return Text(
          'Last sale: $prices',
          style: const TextStyle(
            fontSize: 10,
            color: AppColors.textSecondary,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

class _LastPurchasePricesLine extends ConsumerWidget {
  const _LastPurchasePricesLine({required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(purchaseUnitPriceHistoryProvider(itemId));
    return history.when(
      data: (prices) {
        if (prices.isEmpty) return const SizedBox.shrink();
        final formatted = prices
            .take(5)
            .map(
              (e) => NumberFormat.currency(
                locale: 'en_IN',
                symbol: '₹',
                decimalDigits: 0,
              ).format(e),
            )
            .join(', ');
        return Text(
          'Last purchase: $formatted',
          style: const TextStyle(
            fontSize: 10,
            color: AppColors.textSecondary,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}
