import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_providers.dart';
import 'package:billing_baba/features/inventory/application/inventory_stock_calculator.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_item_list_thumbnail.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_stock_utils.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/shared/widgets/app_ellipsis_text.dart';
import 'package:billing_baba/shared/widgets/share_menu_button.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

enum InventoryDetailHeaderMode { product, service }

/// Shared Products/Services detail header — same chrome, mode-specific fields.
class InventoryDetailHeader extends StatelessWidget {
  const InventoryDetailHeader({
    required this.item,
    required this.mode,
    this.stockMetrics,
    this.stockSummary,
    this.latestStockUpdate,
    this.categoryName,
    this.actionLabel,
    this.onAction,
    this.onShare,
    this.onShareChannelSelected,
    super.key,
  });

  final InventoryItem item;
  final InventoryDetailHeaderMode mode;
  final ItemStockMetrics? stockMetrics;
  final ProductStockSummary? stockSummary;
  final LatestStockUpdate? latestStockUpdate;
  final String? categoryName;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onShare;
  final ValueChanged<ShareChannel>? onShareChannelSelected;

  static final _currencyFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static const double _thumbSize = 84;

  static const Color _moneyValueColor = inventoryPositiveColor;
  static const Color _outOfStockQuantityColor = Color(0xFFE57373);

  @override
  Widget build(BuildContext context) {
    final left = _leftLines();
    final right = _rightLines();

    return ColoredBox(
      color: AppColors.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm + 2,
          AppSpacing.md,
          AppSpacing.sm + 4,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InventoryItemListThumbnail(
              item: item,
              size: _thumbSize,
              borderRadius: 8,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: AppEllipsisText(
                                item.name.toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            if (onShareChannelSelected != null) ...[
                              const SizedBox(width: AppSpacing.sm),
                              Tooltip(
                                message: 'Share item',
                                child: ShareMenuButton(
                                  overlayOffset: const Offset(-24, 32),
                                  onChannelSelected: onShareChannelSelected,
                                  child: Transform.flip(
                                    flipX: true,
                                    child: const Icon(
                                      Icons.reply_outlined,
                                      size: 18,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            ] else if (onShare != null) ...[
                              const SizedBox(width: AppSpacing.sm),
                              IconButton(
                                onPressed: onShare,
                                icon: Transform.flip(
                                  flipX: true,
                                  child: const Icon(
                                    Icons.reply_outlined,
                                    size: 18,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                tooltip: 'Share item',
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.all(4),
                                constraints: const BoxConstraints(
                                  minWidth: 28,
                                  minHeight: 28,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (actionLabel != null && onAction != null) ...[
                        const SizedBox(width: AppSpacing.sm),
                        _InventoryDetailAdjustButton(
                          label: actionLabel!,
                          onPressed: onAction,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final line in left)
                              InventoryDetailMetaLine(
                                label: line.label,
                                value: line.value,
                                valueColor: line.valueColor,
                                valueSuffix: line.valueSuffix,
                                leading: line.leading,
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final line in right)
                              InventoryDetailMetaLine(
                                label: line.label,
                                value: line.value,
                                valueColor: line.valueColor,
                                valueSuffix: line.valueSuffix,
                                leading: line.leading,
                                alignEnd: true,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _suffixOrNull(String suffix) => suffix.isEmpty ? null : suffix;

  List<_MetaData> _leftLines() {
    return [
      _MetaData(
        label: 'Sale Price',
        value: _formatMoney(item.salePrice),
        valueSuffix: _suffixOrNull(item.salePriceTaxSuffix),
        valueColor: _moneyValueColor,
      ),
      _MetaData(
        label: 'Purchase Price',
        value: _formatMoney(item.purchasePrice),
        valueSuffix: _suffixOrNull(item.purchasePriceTaxSuffix),
        valueColor: _moneyValueColor,
      ),
    ];
  }

  List<_MetaData> _rightLines() {
    if (mode == InventoryDetailHeaderMode.service) {
      return [
        _MetaData(
          label: 'Category',
          value: (categoryName?.trim().isNotEmpty ?? false)
              ? categoryName!
              : inventoryEmDash,
        ),
        _MetaData(
          label: 'Unit',
          value: (item.baseUnitShortName?.trim().isNotEmpty ?? false)
              ? item.baseUnitShortName!
              : inventoryEmDash,
        ),
      ];
    }

    final summary = stockSummary;
    final metrics =
        stockMetrics ?? InventoryStockCalculator.metricsFromItem(item);
    final quantity = metrics.physicalQuantity;
    final showStockWarning = quantity <= 0 || _isLowStock(quantity);

    return [
      _MetaData(
        label: 'Stock Quantity',
        value: formatQuantityValue(quantity),
        valueColor: showStockWarning
            ? _outOfStockQuantityColor
            : listQuantityColor(
                quantity,
                reorderLevel: item.reorderLevel,
              ),
        leading: showStockWarning
            ? const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 14,
                  color: _outOfStockQuantityColor,
                ),
              )
            : null,
      ),
      _MetaData(
        label: 'Stock Value',
        value: _formatMoney(summary?.stockValue ?? 0),
        valueColor: _moneyValueColor,
      ),
    ];
  }

  bool _isLowStock(double quantity) {
    final reorder = item.reorderLevel;
    return reorder != null && quantity > 0 && quantity <= reorder;
  }

  String _formatMoney(double? amount) {
    return _currencyFormat.format(amount ?? 0);
  }
}

class _InventoryDetailAdjustButton extends StatelessWidget {
  const _InventoryDetailAdjustButton({
    required this.label,
    this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: inventoryTabActiveColor,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(0, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      icon: const Icon(Icons.tune, size: 18),
      label: Text(
        label.toUpperCase(),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class InventoryDetailMetaLine extends StatelessWidget {
  const InventoryDetailMetaLine({
    required this.label,
    required this.value,
    this.valueColor,
    this.valueSuffix,
    this.leading,
    this.alignEnd = false,
    super.key,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final String? valueSuffix;
  final Widget? leading;
  final bool alignEnd;

  static const _labelStyle = TextStyle(
    fontSize: 12,
    height: 1.5,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
    letterSpacing: 0.2,
  );

  static const _valueStyle = TextStyle(
    fontSize: 12,
    height: 1.5,
    fontWeight: FontWeight.w600,
  );

  static const _suffixStyle = TextStyle(
    fontSize: 11,
    height: 1.5,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: alignEnd
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          ?leading,
          Flexible(
            child: Wrap(
              alignment: alignEnd ? WrapAlignment.end : WrapAlignment.start,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${label.toUpperCase()}: ', style: _labelStyle),
                Text(
                  value,
                  style: _valueStyle.copyWith(
                    color: valueColor ?? AppColors.textPrimary,
                  ),
                ),
                if (valueSuffix != null)
                  Text(valueSuffix!, style: _suffixStyle),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaData {
  const _MetaData({
    required this.label,
    required this.value,
    this.valueColor,
    this.valueSuffix,
    this.leading,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final String? valueSuffix;
  final Widget? leading;
}
