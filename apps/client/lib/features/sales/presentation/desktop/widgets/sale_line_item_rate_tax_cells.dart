import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/compact_number_field.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_generic_select_dropdown.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_line_items_table_layout.dart';
import 'package:flutter/material.dart';

typedef SaleLineItemRateChanged =
    void Function({
      required double pricePerUnit,
      required bool priceIsTaxInclusive,
    });

typedef SaleLineItemTaxChanged = void Function(double taxPercent);

/// Rate column with optional inclusive/exclusive tax toggle (Transaction settings).
class SaleLineItemRateCell extends StatelessWidget {
  const SaleLineItemRateCell({
    required this.pricePerUnit,
    required this.priceIsTaxInclusive,
    required this.taxPercent,
    required this.allowInclusiveExclusiveTax,
    required this.onRateChanged,
    required this.onTaxPercentChanged,
    this.borderless = true,
    this.fieldHeight = SaleLineItemTableLayout.cellFieldHeight,
    super.key,
  });

  final double pricePerUnit;
  final bool priceIsTaxInclusive;
  final double taxPercent;
  final bool allowInclusiveExclusiveTax;
  final SaleLineItemRateChanged onRateChanged;
  final SaleLineItemTaxChanged onTaxPercentChanged;
  final bool borderless;
  final double fieldHeight;

  @override
  Widget build(BuildContext context) {
    final rateField = CompactNumberField(
      value: pricePerUnit,
      hintText: '0',
      borderless: borderless,
      fieldHeight: fieldHeight,
      onChanged: (value) => onRateChanged(
        pricePerUnit: value,
        priceIsTaxInclusive: priceIsTaxInclusive,
      ),
    );

    if (!allowInclusiveExclusiveTax) {
      return rateField;
    }

    return Row(
      children: [
        Expanded(child: rateField),
        const SizedBox(width: 2),
        SizedBox(
          width: 72,
          child: SaleGenericSelectDropdown(
            value: priceIsTaxInclusive ? 'With Tax' : 'Without Tax',
            options: salePriceTaxModes,
            hintText: '',
            highlight: SaleDropdownHighlight.red,
            compact: true,
            triggerHeight: fieldHeight,
            minMenuWidth: 132,
            borderless: borderless,
            onSelected: (value) {
              onRateChanged(
                pricePerUnit: pricePerUnit,
                priceIsTaxInclusive: value == 'With Tax',
              );
            },
          ),
        ),
      ],
    );
  }
}

/// GST % dropdown; disabled styling when price is tax-exclusive and setting is on.
class SaleLineItemTaxPercentCell extends StatelessWidget {
  const SaleLineItemTaxPercentCell({
    required this.taxPercent,
    required this.priceIsTaxInclusive,
    required this.allowInclusiveExclusiveTax,
    required this.onTaxPercentChanged,
    this.borderless = true,
    this.fieldHeight = SaleLineItemTableLayout.cellFieldHeight,
    super.key,
  });

  final double taxPercent;
  final bool priceIsTaxInclusive;
  final bool allowInclusiveExclusiveTax;
  final SaleLineItemTaxChanged onTaxPercentChanged;
  final bool borderless;
  final double fieldHeight;

  @override
  Widget build(BuildContext context) {
    final dropdown = SaleGenericSelectDropdown(
      value: taxLabelForPercent(taxPercent),
      options: SaleDropdownOptions.taxSlabs,
      highlight: SaleDropdownHighlight.red,
      compact: true,
      triggerHeight: fieldHeight,
      minMenuWidth: 88,
      borderless: borderless,
      onSelected: (value) => onTaxPercentChanged(saleTaxSlabs[value] ?? 0),
    );

    if (!allowInclusiveExclusiveTax) {
      return dropdown;
    }

    return IgnorePointer(
      ignoring: !priceIsTaxInclusive,
      child: Opacity(
        opacity: priceIsTaxInclusive ? 1 : 0.45,
        child: dropdown,
      ),
    );
  }
}
