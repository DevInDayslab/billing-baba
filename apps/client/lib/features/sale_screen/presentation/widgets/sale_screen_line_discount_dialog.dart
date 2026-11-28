import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/pos/application/pos_cart_provider.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/pos_item_thumbnail.dart';
import 'package:billing_baba/features/pos/utils/pos_line_discount_distribution.dart';
import 'package:billing_baba/features/sales/utils/sale_price_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

final _currency = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

const _tintPurple = Color(0xFFF5F0FF);
const _tintPurpleBorder = Color(0xFFE8DEFF);
const _infoBackground = Color(0xFFF5F5F5);

enum _BulkDiscountMode { amount, percent }

enum _LineDiscountEntryMode { percent, amount }

class SaleScreenLineDiscountDialog extends ConsumerStatefulWidget {
  const SaleScreenLineDiscountDialog({
    required this.cartSessionKey,
    required this.lines,
    super.key,
  });

  final String cartSessionKey;
  final List<CartItem> lines;

  static Future<void> show(
    BuildContext context, {
    required String cartSessionKey,
    required List<CartItem> lines,
  }) {
    return showDialog<void>(
      context: context,
      builder: (context) => SaleScreenLineDiscountDialog(
        cartSessionKey: cartSessionKey,
        lines: lines,
      ),
    );
  }

  @override
  ConsumerState<SaleScreenLineDiscountDialog> createState() =>
      _SaleScreenLineDiscountDialogState();
}

class _SaleScreenLineDiscountDialogState
    extends ConsumerState<SaleScreenLineDiscountDialog> {
  _BulkDiscountMode _bulkMode = _BulkDiscountMode.percent;
  _LineDiscountEntryMode _lineEntryMode = _LineDiscountEntryMode.percent;

  final _bulkAmountController = TextEditingController();
  final _bulkPercentController = TextEditingController();
  final _bulkAmountFocusNode = FocusNode();
  final _bulkPercentFocusNode = FocusNode();

  late final Map<String, double> _discountPercentByItemId;
  final Map<String, TextEditingController> _lineControllers = {};
  String? _errorMessage;

  static const _hintStyle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  @override
  void initState() {
    super.initState();
    _discountPercentByItemId = {
      for (final line in widget.lines)
        line.item.id: line.effectiveLineDiscountPercent,
    };
    for (final line in widget.lines) {
      _lineControllers[line.item.id] = TextEditingController(
        text: _lineControllerText(line),
      );
    }
    _bulkAmountFocusNode.addListener(_onBulkAmountFocusChange);
    _bulkPercentFocusNode.addListener(_onBulkPercentFocusChange);
  }

  @override
  void dispose() {
    _bulkAmountFocusNode.removeListener(_onBulkAmountFocusChange);
    _bulkPercentFocusNode.removeListener(_onBulkPercentFocusChange);
    _bulkAmountFocusNode.dispose();
    _bulkPercentFocusNode.dispose();
    _bulkAmountController.dispose();
    _bulkPercentController.dispose();
    for (final c in _lineControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  double get _maxBulkAmount => PosLineDiscountDistribution.sumPositiveGross(
    widget.lines.map((l) => l.lineDiscountBaseGross).toList(),
  );

  String _lineControllerText(CartItem line) {
    final percent = _discountPercentByItemId[line.item.id] ?? 0;
    if (_lineEntryMode == _LineDiscountEntryMode.percent) {
      return percent > 0 ? percent.toStringAsFixed(0) : '';
    }
    final amount = line.lineDiscountBaseGross * percent / 100;
    return amount > 0 ? amount.toStringAsFixed(2) : '';
  }

  void _syncLineControllerText(String itemId) {
    final line = widget.lines.firstWhere((l) => l.item.id == itemId);
    _lineControllers[itemId]?.text = _lineControllerText(line);
  }

  void _onBulkAmountFocusChange() {
    if (_bulkAmountFocusNode.hasFocus) {
      _clearZeroLikeBulkAmount();
    }
  }

  void _onBulkPercentFocusChange() {
    if (_bulkPercentFocusNode.hasFocus) {
      _clearZeroLikeBulkPercent();
    }
  }

  void _clearZeroLikeBulkAmount() {
    final trimmed = _bulkAmountController.text.trim();
    if (trimmed.isNotEmpty && SalePriceInput.parse(trimmed) == 0) {
      _bulkAmountController.clear();
    }
  }

  void _clearZeroLikeBulkPercent() {
    final trimmed = _bulkPercentController.text.trim();
    final parsed = double.tryParse(trimmed);
    if (trimmed.isNotEmpty && (parsed == null || parsed == 0)) {
      _bulkPercentController.clear();
    }
  }

  void _applyBulkToLines() {
    setState(() {
      _errorMessage = null;
      if (_bulkMode == _BulkDiscountMode.percent) {
        final percent =
            double.tryParse(_bulkPercentController.text.trim()) ?? 0;
        if (percent <= 0) return;
        final clamped = percent.clamp(0, 100).toDouble();
        for (final line in widget.lines) {
          _discountPercentByItemId[line.item.id] = clamped;
          _syncLineControllerText(line.item.id);
        }
        return;
      }

      final total = SalePriceInput.parse(_bulkAmountController.text.trim());
      if (total <= 0) return;
      if (_maxBulkAmount <= 0) {
        _errorMessage = 'Add billable amounts before applying a discount.';
        return;
      }
      if (total > _maxBulkAmount) {
        _errorMessage =
            'Discount must be ${_currency.format(_maxBulkAmount)} or less.';
        return;
      }

      final grossList = widget.lines
          .map((l) => l.lineDiscountBaseGross)
          .toList();
      final shares = PosLineDiscountDistribution.distributeAmountByGrossWeights(
        grossList,
        total,
      );
      for (var i = 0; i < widget.lines.length; i++) {
        final line = widget.lines[i];
        final percent = PosLineDiscountDistribution.grossWeightDiscountPercent(
          grossTotal: line.lineDiscountBaseGross,
          discountAmount: shares[i],
        );
        _discountPercentByItemId[line.item.id] = percent;
        _syncLineControllerText(line.item.id);
      }
    });
  }

  void _onLineFieldChanged(CartItem line, String value) {
    setState(() {
      _errorMessage = null;
      if (_lineEntryMode == _LineDiscountEntryMode.percent) {
        final percent = double.tryParse(value.trim()) ?? 0;
        _discountPercentByItemId[line.item.id] = percent
            .clamp(0, 100)
            .toDouble();
        return;
      }
      final amount = SalePriceInput.parse(value.trim());
      final percent = PosLineDiscountDistribution.grossWeightDiscountPercent(
        grossTotal: line.lineDiscountBaseGross,
        discountAmount: amount,
      );
      _discountPercentByItemId[line.item.id] = percent;
    });
  }

  void _onLineEntryModeChanged(_LineDiscountEntryMode mode) {
    setState(() {
      _lineEntryMode = mode;
      for (final line in widget.lines) {
        _syncLineControllerText(line.item.id);
      }
    });
  }

  bool get _canApply => widget.lines.isNotEmpty;

  void _apply() {
    if (_bulkMode == _BulkDiscountMode.amount) {
      final total = SalePriceInput.parse(_bulkAmountController.text.trim());
      if (total > 0 && total > _maxBulkAmount) {
        setState(
          () => _errorMessage =
              'Discount must be ${_currency.format(_maxBulkAmount)} or less.',
        );
        return;
      }
    }

    final notifier = ref.read(
      posCartProvider(sessionKey: widget.cartSessionKey).notifier,
    );
    notifier.applyLineDiscountPercents(
      Map<String, double>.from(_discountPercentByItemId),
    );
    Navigator.of(context).pop();
  }

  void _showSelectedItems() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Selected items'),
        content: SizedBox(
          width: 360,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: widget.lines.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final line = widget.lines[index];
              return ListTile(
                leading: PosItemThumbnail(item: line.item, size: 40),
                title: Text(line.item.name),
                subtitle: Text(
                  'Qty ${line.quantity} · ${_currency.format(line.unitPrice)}',
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final maxDialogHeight = MediaQuery.sizeOf(context).height * 0.88;
    final count = widget.lines.length;

    return Dialog(
      alignment: Alignment.center,
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.lg,
      ),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: maxDialogHeight,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.md,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _tintPurple,
                      borderRadius: AppRadius.mdBorder,
                    ),
                    child: const Icon(
                      LucideIcons.percent,
                      size: 22,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Discount per item',
                          style: textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Set discounts on selected lines. Bulk discounts '
                          'split by each line’s amount.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SelectedItemsBar(
                      count: count,
                      lines: widget.lines,
                      onViewItems: _showSelectedItems,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Apply to all selected',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: _DiscountTypeCard(
                            label: 'By percentage',
                            symbol: '%',
                            selected: _bulkMode == _BulkDiscountMode.percent,
                            onTap: () => setState(() {
                              _bulkMode = _BulkDiscountMode.percent;
                              _errorMessage = null;
                            }),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _DiscountTypeCard(
                            label: 'By amount',
                            symbol: '₹',
                            selected: _bulkMode == _BulkDiscountMode.amount,
                            onTap: () => setState(() {
                              _bulkMode = _BulkDiscountMode.amount;
                              _errorMessage = null;
                            }),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (_bulkMode == _BulkDiscountMode.percent) ...[
                      TextField(
                        controller: _bulkPercentController,
                        focusNode: _bulkPercentFocusNode,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d{0,2}'),
                          ),
                        ],
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: InputDecoration(
                          suffixText: '%',
                          hintText: '0',
                          hintStyle: _hintStyle,
                          filled: true,
                          fillColor: AppColors.surface,
                          border: OutlineInputBorder(
                            borderRadius: AppRadius.mdBorder,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.md,
                          ),
                        ),
                        onChanged: (_) => _applyBulkToLines(),
                      ),
                    ] else ...[
                      TextField(
                        controller: _bulkAmountController,
                        focusNode: _bulkAmountFocusNode,
                        keyboardType: SalePriceInput.keyboardType,
                        inputFormatters: SalePriceInput.formatters,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: InputDecoration(
                          prefixText: '₹ ',
                          hintText: _maxBulkAmount > 0
                              ? 'Max ${_currency.format(_maxBulkAmount)}'
                              : '0.00',
                          hintStyle: _hintStyle,
                          filled: true,
                          fillColor: AppColors.surface,
                          border: OutlineInputBorder(
                            borderRadius: AppRadius.mdBorder,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.md,
                          ),
                        ),
                        onChanged: (_) => _applyBulkToLines(),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    const _HowItWorksBox(
                      body:
                          'Bulk amount is shared by each line’s selling value '
                          '(rate × qty), not split equally across lines.',
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        _errorMessage!,
                        style: const TextStyle(
                          color: AppColors.error,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Per line',
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        _LineEntryModeSwitch(
                          mode: _lineEntryMode,
                          onModeChanged: _onLineEntryModeChanged,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (final line in widget.lines) ...[
                      _LineDiscountRow(
                        line: line,
                        controller: _lineControllers[line.item.id]!,
                        entryMode: _lineEntryMode,
                        discountPercent:
                            _discountPercentByItemId[line.item.id] ?? 0,
                        onChanged: (v) => _onLineFieldChanged(line, v),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _canApply ? _apply : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.check, size: 20),
                      label: const Text('Apply'),
                    ),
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

class _SelectedItemsBar extends StatelessWidget {
  const _SelectedItemsBar({
    required this.count,
    required this.lines,
    required this.onViewItems,
  });

  final int count;
  final List<CartItem> lines;
  final VoidCallback onViewItems;

  @override
  Widget build(BuildContext context) {
    final thumbs = lines.take(3).toList();

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: _tintPurple,
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: _tintPurpleBorder),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.shoppingCart,
            size: 18,
            color: AppColors.primary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              '$count selected item${count == 1 ? '' : 's'}',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ),
          for (final line in thumbs) ...[
            PosItemThumbnail(item: line.item, size: 32),
            const SizedBox(width: 4),
          ],
          TextButton(
            onPressed: onViewItems,
            child: const Text('View items >'),
          ),
        ],
      ),
    );
  }
}

class _DiscountTypeCard extends StatelessWidget {
  const _DiscountTypeCard({
    required this.label,
    required this.symbol,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String symbol;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.mdBorder,
        child: Ink(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: selected ? _tintPurple : AppColors.surface,
            borderRadius: AppRadius.mdBorder,
            border: Border.all(
              color: selected ? AppColors.primary : const Color(0xFFE0E0E0),
            ),
          ),
          child: Row(
            children: [
              Text(
                symbol,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: selected ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LineEntryModeSwitch extends StatelessWidget {
  const _LineEntryModeSwitch({
    required this.mode,
    required this.onModeChanged,
  });

  final _LineDiscountEntryMode mode;
  final ValueChanged<_LineDiscountEntryMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.chipBorder),
        borderRadius: AppRadius.mdBorder,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ModeChip(
            label: '%',
            selected: mode == _LineDiscountEntryMode.percent,
            onTap: () => onModeChanged(_LineDiscountEntryMode.percent),
          ),
          Container(width: 1, height: 32, color: AppColors.chipBorder),
          _ModeChip(
            label: '₹',
            selected: mode == _LineDiscountEntryMode.amount,
            onTap: () => onModeChanged(_LineDiscountEntryMode.amount),
          ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.12)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 32,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LineDiscountPricingHint extends StatelessWidget {
  const _LineDiscountPricingHint({
    required this.line,
    required this.newRate,
  });

  final CartItem line;
  final double newRate;

  @override
  Widget build(BuildContext context) {
    final mrp = line.item.mrp;
    final hasMrp = mrp != null && mrp > 0;
    final selling = line.catalogUnitPrice;
    final hintStyle = const TextStyle(
      fontSize: 11,
      color: AppColors.textSecondary,
    );
    final strikeStyle = hintStyle.copyWith(
      decoration: TextDecoration.lineThrough,
    );

    return Text.rich(
      TextSpan(
        style: hintStyle,
        children: [
          TextSpan(text: 'Qty ${line.quantity} · '),
          if (hasMrp) ...[
            const TextSpan(text: 'MRP '),
            TextSpan(text: _currency.format(mrp), style: strikeStyle),
            const TextSpan(text: ' · '),
          ],
          const TextSpan(text: 'SP '),
          TextSpan(
            text: _currency.format(selling),
            style: selling > newRate + 0.0001 ? strikeStyle : hintStyle,
          ),
          const TextSpan(text: ' · Rate '),
          TextSpan(
            text: _currency.format(newRate),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _LineDiscountRow extends StatelessWidget {
  const _LineDiscountRow({
    required this.line,
    required this.controller,
    required this.entryMode,
    required this.discountPercent,
    required this.onChanged,
  });

  final CartItem line;
  final TextEditingController controller;
  final _LineDiscountEntryMode entryMode;
  final double discountPercent;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final baseGross = line.lineDiscountBaseGross;
    final discountAmount = baseGross * discountPercent / 100;
    final afterDiscount = baseGross - discountAmount;
    final newRate = line.unitPriceForLineDiscountPercent(discountPercent);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: _tintPurple.withValues(alpha: 0.35),
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: _tintPurpleBorder),
      ),
      child: Row(
        children: [
          PosItemThumbnail(item: line.item, size: 36),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                _LineDiscountPricingHint(line: line, newRate: newRate),
              ],
            ),
          ),
          SizedBox(
            width: 72,
            child: TextField(
              controller: controller,
              keyboardType: entryMode == _LineDiscountEntryMode.percent
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : SalePriceInput.keyboardType,
              inputFormatters: entryMode == _LineDiscountEntryMode.percent
                  ? [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}'),
                      ),
                    ]
                  : SalePriceInput.formatters,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                isDense: true,
                suffixText: entryMode == _LineDiscountEntryMode.percent
                    ? '%'
                    : null,
                prefixText: entryMode == _LineDiscountEntryMode.amount
                    ? '₹'
                    : null,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 8,
                ),
                border: OutlineInputBorder(
                  borderRadius: AppRadius.smBorder,
                ),
              ),
              onChanged: onChanged,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 72,
            child: Text(
              _currency.format(afterDiscount),
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HowItWorksBox extends StatelessWidget {
  const _HowItWorksBox({required this.body});

  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: _infoBackground,
        borderRadius: AppRadius.mdBorder,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline,
            size: 20,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'How it works',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
