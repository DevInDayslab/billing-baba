import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_service.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:billing_baba/shared/widgets/desktop_scrollbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum SaleScreenGstSellingRateDialogResult {
  cancelled,
  proceedWithout,
  saved,
}

final _currency = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

/// Prompt when a GST bill includes items whose purchase price is ex-tax and no
/// GST-inclusive selling rate is on file.
class SaleScreenGstSellingRateDialog extends ConsumerStatefulWidget {
  const SaleScreenGstSellingRateDialog({
    required this.lines,
    super.key,
  });

  final List<CartItem> lines;

  static Future<SaleScreenGstSellingRateDialogResult> show(
    BuildContext context, {
    required List<CartItem> lines,
  }) {
    return showDialog<SaleScreenGstSellingRateDialogResult>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      builder: (context) => SaleScreenGstSellingRateDialog(lines: lines),
    ).then((value) => value ?? SaleScreenGstSellingRateDialogResult.cancelled);
  }

  @override
  ConsumerState<SaleScreenGstSellingRateDialog> createState() =>
      _SaleScreenGstSellingRateDialogState();
}

class _SaleScreenGstSellingRateDialogState
    extends ConsumerState<SaleScreenGstSellingRateDialog> {
  late final Map<String, TextEditingController> _controllers;
  late final Map<String, FocusNode> _focusNodes;
  final _listController = ScrollController();
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final line in widget.lines)
        line.item.id: TextEditingController(
          text: line.item.price > 0
              ? formatIndianItemPriceField(line.item.price)
              : '',
        ),
    };
    _focusNodes = {
      for (final line in widget.lines) line.item.id: FocusNode(),
    };
  }

  @override
  void dispose() {
    _listController.dispose();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _saveAndClose() async {
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final service = await ref.read(inventoryServiceProvider.future);
      for (final line in widget.lines) {
        final raw = _controllers[line.item.id]?.text ?? '';
        final price = parseIndianItemPriceInput(raw);
        if (price <= 0) {
          setState(() {
            _errorMessage =
                'Enter GST selling rate (incl. tax) for ${line.item.name}.';
            _isSaving = false;
          });
          return;
        }
        final updated = await service.saveGstInclusiveSalePrice(
          itemId: line.item.id,
          gstInclusivePrice: price,
        );
        ref
            .read(inventoryItemsProvider.notifier)
            .patchItemPricingTax(
              itemId: line.item.id,
              purchasePriceTaxInclusive: updated.purchasePriceTaxInclusive,
              salePriceTaxInclusive: updated.salePriceTaxInclusive,
              gstInclusiveSalePrice: updated.gstInclusiveSalePrice,
              salePrice: updated.salePrice,
            );
      }
      if (!mounted) return;
      Navigator.of(context).pop(SaleScreenGstSellingRateDialogResult.saved);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = OfflineUiMessages.messageFor(error);
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Dialog(
      backgroundColor: AppColors.surface,
      elevation: 8,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xl,
      ),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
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
                      color: const Color(0xFFFFF3E0),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: const Icon(
                      LucideIcons.receipt,
                      size: 22,
                      color: Color(0xFFF57C00),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'GST selling rate required',
                          style: textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Some items have purchase price without tax. Enter a '
                          'GST-inclusive selling rate for each item below, or '
                          'proceed without updating.',
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _isSaving
                        ? null
                        : () => Navigator.of(context).pop(
                            SaleScreenGstSellingRateDialogResult.cancelled,
                          ),
                    icon: const Icon(LucideIcons.x, size: 20),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(
                      'Item',
                      style: saleFieldLabelStyle.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    flex: 4,
                    child: Text(
                      'GST selling rate (incl. tax)',
                      style: saleFieldLabelStyle.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: DesktopScrollbar(
                controller: _listController,
                child: ListView.separated(
                  controller: _listController,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    0,
                    AppSpacing.lg,
                    AppSpacing.sm,
                  ),
                  shrinkWrap: true,
                  itemCount: widget.lines.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final line = widget.lines[index];
                    final controller = _controllers[line.item.id]!;
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAFAFA),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(color: saleFieldBorderColor),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 5,
                              child: Text(
                                line.item.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: saleFieldTextStyle.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              flex: 4,
                              child: TextField(
                                controller: controller,
                                focusNode: _focusNodes[line.item.id],
                                style: saleFieldTextStyle,
                                decoration: buildSaleFieldDecoration(
                                  hint: line.item.price > 0
                                      ? _currency.format(line.item.price)
                                      : 'Enter rate',
                                  compact: true,
                                  filled: true,
                                ),
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: const [
                                  indianItemPriceInputFormatter,
                                ],
                                enabled: !_isSaving,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (_errorMessage != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  0,
                ),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(
                    color: AppColors.error,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  TextButton(
                    onPressed: _isSaving
                        ? null
                        : () => Navigator.of(context).pop(
                            SaleScreenGstSellingRateDialogResult.proceedWithout,
                          ),
                    child: const Text('Proceed without adding'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _isSaving ? null : _saveAndClose,
                    child: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save rates'),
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
