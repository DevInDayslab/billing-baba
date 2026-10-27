import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_service.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
        ref.read(inventoryItemsProvider.notifier).patchItemPricingTax(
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
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3E0),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      LucideIcons.receipt,
                      size: 22,
                      color: Color(0xFFF57C00),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'GST selling rate required',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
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
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Some items have purchase price without tax. Add a GST-inclusive '
                'selling rate on the item, or proceed without updating.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shrinkWrap: true,
                itemCount: widget.lines.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final line = widget.lines[index];
                  final controller = _controllers[line.item.id]!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.item.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextField(
                        controller: controller,
                        focusNode: _focusNodes[line.item.id],
                        decoration: InputDecoration(
                          labelText: 'GST selling rate (incl. tax)',
                          hintText: _currency.format(line.item.price),
                          isDense: true,
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: const [
                          indianItemPriceInputFormatter,
                        ],
                        enabled: !_isSaving,
                      ),
                    ],
                  );
                },
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(
                    color: AppColors.error,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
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
