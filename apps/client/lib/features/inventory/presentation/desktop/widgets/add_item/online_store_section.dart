import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/presentation/shared/price_amount_in_words_hint.dart';
import 'package:billing_baba/features/pricing/models/price_tier.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:flutter/material.dart';

/// Online Store tab — flat grid matching the general information field style.
class OnlineStoreSection extends StatelessWidget {
  const OnlineStoreSection({
    required this.itemType,
    required this.priceController,
    required this.onPriceChanged,
    this.descriptionController,
    this.onDescriptionChanged,
    this.sameAsSalePrice = false,
    this.onSameAsSalePriceChanged,
    this.showSameAsSalePrice = true,
    this.variableTierPricing = false,
    this.onVariableTierPricingChanged,
    this.priceAmount = 0,
    this.wholesalePriceController,
    this.onWholesalePriceChanged,
    this.wholesalePriceAmount = 0,
    this.taxMode,
    super.key,
  });

  /// Online prices follow the item's sale price tax mode.
  final PriceTaxMode? taxMode;

  final bool sameAsSalePrice;
  final ValueChanged<bool>? onSameAsSalePriceChanged;

  /// "Same as sale price" is offered only once a sale price has been entered.
  final bool showSameAsSalePrice;

  /// When ticked the online price differs by the party's tier: the main price
  /// becomes the Retail price and a Wholesale price is added.
  final bool variableTierPricing;
  final ValueChanged<bool>? onVariableTierPricingChanged;
  final double priceAmount;
  final TextEditingController? wholesalePriceController;
  final ValueChanged<double>? onWholesalePriceChanged;
  final double wholesalePriceAmount;

  final ItemType itemType;
  final TextEditingController priceController;
  final ValueChanged<double> onPriceChanged;
  final TextEditingController? descriptionController;
  final ValueChanged<String>? onDescriptionChanged;

  bool get _isProduct => itemType == ItemType.product;

  Widget _amountField({
    required String label,
    required TextEditingController controller,
    required ValueChanged<double> onChanged,
    required double amount,
    bool readOnly = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppFormField(
          label: label,
          floatingLabel: true,
          child: TextField(
            controller: controller,
            readOnly: readOnly,
            style: saleFieldTextStyle,
            decoration: buildFormControlDecoration(labelText: label),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: const [indianItemPriceInputFormatter],
            onChanged: (v) => onChanged(parseIndianItemPriceInput(v)),
          ),
        ),
        PriceAmountInWordsHint(amount: amount, enabled: true),
      ],
    );
  }

  /// Centres [child] on the height of a text field so it lines up with the box
  /// even when the field has an amount-in-words line below it.
  Widget _alignedWithField(Widget child) {
    return SizedBox(
      height: saleFieldHeight,
      child: Align(alignment: Alignment.centerLeft, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final variable =
        _isProduct &&
        variableTierPricing &&
        wholesalePriceController != null &&
        onWholesalePriceChanged != null;
    final baseLabel = variable
        ? PriceTier.labelFor(PriceTier.retail)
        : (_isProduct ? 'Online Store Price' : 'Online Service Price');
    final priceLabel = taxMode?.appendTo(baseLabel) ?? baseLabel;
    final wholesaleBase = PriceTier.labelFor(PriceTier.wholesale);
    final wholesaleLabel = taxMode?.appendTo(wholesaleBase) ?? wholesaleBase;

    final sameAsSaleVisible =
        showSameAsSalePrice && onSameAsSalePriceChanged != null;
    final sameAsSale = sameAsSaleVisible && sameAsSalePrice;
    final showVariableToggle =
        _isProduct && onVariableTierPricingChanged != null;
    final cells = <FormGridCell>[
      FormGridCell(
        span: 4,
        child: _amountField(
          label: priceLabel,
          controller: priceController,
          onChanged: onPriceChanged,
          amount: priceAmount,
          readOnly: sameAsSale,
        ),
      ),
      if (sameAsSaleVisible) ...[
        FormGridCell(
          span: 4,
          child: _alignedWithField(
            _PillToggle(
              label: 'Same as sale price',
              value: sameAsSalePrice,
              onChanged: onSameAsSalePriceChanged!,
            ),
          ),
        ),
      ],
      if (showVariableToggle)
        FormGridCell(
          span: 4,
          child: _alignedWithField(
            _PillToggle(
              label: 'Variable tier pricing',
              value: variableTierPricing,
              onChanged: onVariableTierPricingChanged!,
            ),
          ),
        ),
    ];
    final usedSpan = cells.fold<int>(0, (sum, cell) => sum + cell.span);
    if (variable) {
      // Wholesale price drops onto its own row, directly under the main price.
      if (usedSpan < 12) {
        cells.add(FormGridCell(span: 12 - usedSpan, child: const SizedBox()));
      }
      cells.add(
        FormGridCell(
          span: 4,
          child: _amountField(
            label: wholesaleLabel,
            controller: wholesalePriceController!,
            onChanged: onWholesalePriceChanged!,
            amount: wholesalePriceAmount,
          ),
        ),
      );
    }

    if (!_isProduct &&
        descriptionController != null &&
        onDescriptionChanged != null) {
      cells.add(
        FormGridCell(
          span: 8,
          child: AppFormField(
            label: 'Online Service Description',
            floatingLabel: true,
            child: TextField(
              controller: descriptionController,
              style: saleFieldTextStyle,
              decoration: buildFormControlDecoration(
                labelText: 'Online Service Description',
                hint: 'Description shown on online store',
              ),
              minLines: 3,
              maxLines: 6,
              onChanged: onDescriptionChanged,
            ),
          ),
        ),
      );
    }

    return FormGrid(
      rowGap: 12,
      cells: cells,
    );
  }
}

/// Pill switch matching the Product / Service toggle in the dialog header.
class _PillToggle extends StatelessWidget {
  const _PillToggle({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  static const _trackWidth = 44.0;
  static const _trackHeight = 24.0;
  static const _thumbSize = 20.0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            width: _trackWidth,
            height: _trackHeight,
            decoration: BoxDecoration(
              color: value ? AppColors.primary : const Color(0xFFCBD5E1),
              borderRadius: BorderRadius.circular(_trackHeight / 2),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: _thumbSize,
                height: _thumbSize,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: value ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
