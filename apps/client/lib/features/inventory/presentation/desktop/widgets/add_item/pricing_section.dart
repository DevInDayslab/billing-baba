import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/item_settings_info_catalog.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_vyapar_form_widgets.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/presentation/shared/price_amount_in_words_hint.dart';
import 'package:billing_baba/features/inventory/presentation/widgets/item_qty_unit_suffix.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_discount.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_generic_select_dropdown.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:billing_baba/shared/widgets/gst_tax_rate_select_dropdown.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Pricing tab — Sale Price, Purchase Price, and Taxes (Vyapar-style layout).
class PricingSection extends StatelessWidget {
  const PricingSection({
    required this.isService,
    required this.mrpController,
    required this.onMrpChanged,
    required this.mrpSaleDiscountController,
    required this.mrpSaleDiscount,
    required this.onMrpSaleDiscountChanged,
    required this.mrpSaleDiscountKind,
    required this.onMrpSaleDiscountKindChanged,
    required this.mrpWholesaleDiscountController,
    required this.mrpWholesaleDiscount,
    required this.onMrpWholesaleDiscountChanged,
    required this.mrpWholesaleDiscountKind,
    required this.onMrpWholesaleDiscountKindChanged,
    required this.salePriceController,
    required this.salePriceTaxMode,
    required this.onSalePriceChanged,
    required this.onSalePriceTaxModeChanged,
    required this.salePriceDiscountController,
    required this.salePriceDiscount,
    required this.onSalePriceDiscountChanged,
    required this.salePriceDiscountKind,
    required this.onSalePriceDiscountKindChanged,
    required this.wholesalePriceController,
    required this.wholesalePriceTaxMode,
    required this.onWholesalePriceChanged,
    required this.onWholesalePriceTaxModeChanged,
    required this.minWholesaleQtyController,
    required this.onMinWholesaleQtyChanged,
    required this.minWholesaleQtyUnitOptions,
    required this.minWholesaleQtyUnitId,
    required this.onMinWholesaleQtyUnitChanged,
    required this.purchasePriceController,
    required this.purchasePriceTaxMode,
    required this.onPurchasePriceChanged,
    required this.onPurchasePriceTaxModeChanged,
    required this.taxRate,
    required this.onTaxRateChanged,
    required this.showWholesaleSection,
    required this.onAddWholesale,
    this.showPriceAmountInWords = true,
    this.wholesalePriceEnabled = false,
    this.mrpAmount = 0,
    this.salePriceAmount = 0,
    this.wholesalePriceAmount = 0,
    this.purchasePriceAmount = 0,
    this.decimalInputFormatter,
    this.baseUnitId,
    this.showMrp = true,
    this.showMrpSaleDiscount = true,
    this.showMrpWholesaleDiscount = false,
    this.showCalculateTaxBasedOnMrp = false,
    this.calculateTaxBasedOnMrp = false,
    this.onCalculateTaxBasedOnMrpChanged,
    this.mrpLabel = 'MRP',
    this.showSalePriceDiscount = true,
    this.showTaxRate = true,
    this.showTaxMode = true,
    this.showAdditionalCess = false,
    this.additionalCessController,
    this.onAdditionalCessChanged,
    super.key,
  });

  final String? baseUnitId;
  final bool isService;
  final bool showMrp;
  final bool showMrpSaleDiscount;
  final bool showMrpWholesaleDiscount;
  final bool showCalculateTaxBasedOnMrp;
  final bool calculateTaxBasedOnMrp;
  final ValueChanged<bool>? onCalculateTaxBasedOnMrpChanged;
  final String mrpLabel;
  final bool showSalePriceDiscount;
  final bool showTaxRate;

  /// Vyapar hides the With/Without Tax selector when Item-wise Tax is off.
  final bool showTaxMode;
  final bool showAdditionalCess;
  final TextEditingController? additionalCessController;
  final ValueChanged<double>? onAdditionalCessChanged;
  final bool wholesalePriceEnabled;
  final bool showWholesaleSection;
  final VoidCallback onAddWholesale;
  final TextEditingController mrpController;
  final ValueChanged<double> onMrpChanged;
  final TextEditingController mrpSaleDiscountController;
  final double mrpSaleDiscount;
  final ValueChanged<double> onMrpSaleDiscountChanged;
  final PriceDiscountKind mrpSaleDiscountKind;
  final ValueChanged<PriceDiscountKind> onMrpSaleDiscountKindChanged;
  final TextEditingController mrpWholesaleDiscountController;
  final double mrpWholesaleDiscount;
  final ValueChanged<double> onMrpWholesaleDiscountChanged;
  final PriceDiscountKind mrpWholesaleDiscountKind;
  final ValueChanged<PriceDiscountKind> onMrpWholesaleDiscountKindChanged;
  final TextEditingController salePriceController;
  final PriceTaxMode salePriceTaxMode;
  final ValueChanged<double> onSalePriceChanged;
  final ValueChanged<PriceTaxMode> onSalePriceTaxModeChanged;
  final TextEditingController salePriceDiscountController;
  final double salePriceDiscount;
  final ValueChanged<double> onSalePriceDiscountChanged;
  final PriceDiscountKind salePriceDiscountKind;
  final ValueChanged<PriceDiscountKind> onSalePriceDiscountKindChanged;
  final TextEditingController wholesalePriceController;
  final PriceTaxMode wholesalePriceTaxMode;
  final ValueChanged<double> onWholesalePriceChanged;
  final ValueChanged<PriceTaxMode> onWholesalePriceTaxModeChanged;
  final TextEditingController minWholesaleQtyController;
  final ValueChanged<double> onMinWholesaleQtyChanged;
  final List<InventoryUnit> minWholesaleQtyUnitOptions;
  final String? minWholesaleQtyUnitId;
  final ValueChanged<String> onMinWholesaleQtyUnitChanged;
  final TextEditingController purchasePriceController;
  final PriceTaxMode purchasePriceTaxMode;
  final ValueChanged<double> onPurchasePriceChanged;
  final ValueChanged<PriceTaxMode> onPurchasePriceTaxModeChanged;
  final String taxRate;
  final ValueChanged<String> onTaxRateChanged;
  final bool showPriceAmountInWords;
  final double mrpAmount;
  final double salePriceAmount;
  final double wholesalePriceAmount;
  final double purchasePriceAmount;
  final TextInputFormatter? decimalInputFormatter;

  static final _defaultDecimalFormatter = FilteringTextInputFormatter.allow(
    RegExp(r'^\d*\.?\d*'),
  );

  static const List<TextInputFormatter> _priceFormatters = [
    indianItemPriceInputFormatter,
  ];

  /// Shorter than Vyapar’s full copy so the floated label fits beside the kind dropdown.
  static const _mrpSaleDiscountLabel = 'MRP Sale Disc.';
  static const _mrpWholesaleDiscountLabel = 'MRP Wholesale Disc.';

  List<TextInputFormatter> get _qtyFormatters => [
    decimalInputFormatter ?? _defaultDecimalFormatter,
  ];

  List<String> get _taxModeOptions => [
    priceTaxModeLabel(PriceTaxMode.withoutTax),
    priceTaxModeLabel(PriceTaxMode.withTax),
  ];

  void _onTaxMode(String label, ValueChanged<PriceTaxMode> onChanged) {
    onChanged(
      label == priceTaxModeLabel(PriceTaxMode.withTax)
          ? PriceTaxMode.withTax
          : PriceTaxMode.withoutTax,
    );
  }

  static const EdgeInsets _cardPadding = EdgeInsets.all(12);

  static BoxConstraints _trailingSelectConstraints(double width) {
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      minHeight: saleFieldHeight,
      maxHeight: saleFieldHeight,
    );
  }

  InputDecoration _controlDecoration({
    required String labelText,
    Widget? suffixIcon,
    double? trailingSelectWidth,
    bool hasError = false,
  }) {
    return buildFormControlDecoration(
      labelText: labelText,
      suffixIcon: suffixIcon,
      hasError: hasError,
      suffixIconConstraints: trailingSelectWidth == null
          ? null
          : _trailingSelectConstraints(trailingSelectWidth),
    );
  }

  Widget _floatingField({
    required String label,
    required Widget child,
    bool hasError = false,
    String? errorText,
  }) {
    return AppFormField(
      label: label,
      floatingLabel: true,
      hasError: hasError,
      errorText: errorText,
      child: child,
    );
  }

  Widget _percentageDiscountField({
    required String label,
    required TextEditingController controller,
    required double value,
    required PriceDiscountKind kind,
    required ValueChanged<double> onChanged,
    required ValueChanged<PriceDiscountKind> onKindChanged,
  }) {
    final error = ItemPricingDiscount.percentageOverMaxError(
      kind: kind,
      value: value,
    );
    final hasError = error != null;
    return _floatingField(
      label: label,
      hasError: hasError,
      errorText: error,
      child: TextField(
        controller: controller,
        style: saleFieldTextStyle,
        decoration: _controlDecoration(
          labelText: label,
          trailingSelectWidth: _discountKindSuffixWidth,
          hasError: hasError,
          suffixIcon: _discountKindSuffix(
            value: kind,
            onChanged: onKindChanged,
          ),
        ),
        keyboardType: const TextInputType.numberWithOptions(
          decimal: true,
        ),
        inputFormatters: _qtyFormatters,
        onChanged: (v) => onChanged(double.tryParse(v) ?? 0),
      ),
    );
  }

  Widget _discountKindSuffix({
    required PriceDiscountKind value,
    required ValueChanged<PriceDiscountKind> onChanged,
  }) {
    final label = ItemPricingDiscount.labelForKind(value);
    return Align(
      alignment: Alignment.centerRight,
      child: SizedBox(
        width: 108,
        child: SaleGenericSelectDropdown(
          borderless: true,
          compact: true,
          triggerHeight: saleFieldHeight - 20,
          textAlign: TextAlign.end,
          value: label,
          options: ItemPricingDiscount.discountKindLabels,
          onSelected: (v) => onChanged(ItemPricingDiscount.kindFromLabel(v)),
        ),
      ),
    );
  }

  static const double _discountKindSuffixWidth = 108;
  static const double _taxModeSuffixWidth = 112;

  Widget _taxModeSuffix({
    required PriceTaxMode value,
    required ValueChanged<PriceTaxMode> onChanged,
  }) {
    // Suffix gets unbounded width — without a cap the dropdown fills the field.
    return Align(
      alignment: Alignment.centerRight,
      child: SizedBox(
        width: _taxModeSuffixWidth,
        child: SaleGenericSelectDropdown(
          borderless: true,
          compact: true,
          triggerHeight: saleFieldHeight - 20,
          minMenuWidth: 132,
          textAlign: TextAlign.end,
          value: priceTaxModeLabel(value),
          options: _taxModeOptions,
          onSelected: (v) => _onTaxMode(v, onChanged),
        ),
      ),
    );
  }

  Widget _priceField({
    required TextEditingController controller,
    required String label,
    required ValueChanged<double> onChanged,
    required PriceTaxMode taxMode,
    required ValueChanged<PriceTaxMode> onTaxModeChanged,
  }) {
    return _floatingField(
      label: label,
      child: TextField(
        controller: controller,
        style: saleFieldTextStyle,
        decoration: _controlDecoration(
          labelText: label,
          trailingSelectWidth: showTaxMode ? _taxModeSuffixWidth : null,
          suffixIcon: showTaxMode
              ? _taxModeSuffix(value: taxMode, onChanged: onTaxModeChanged)
              : null,
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: _priceFormatters,
        onChanged: (v) => onChanged(parseIndianItemPriceInput(v)),
      ),
    );
  }

  Widget _amountInWords(double amount) {
    return PriceAmountInWordsHint(
      amount: amount,
      enabled: showPriceAmountInWords,
    );
  }

  Widget _buildMrpSection() {
    return FormSection(
      title: mrpLabel,
      padding: _cardPadding,
      hugWidth: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FormGrid(
            rowGap: 12,
            hugWidth: true,
            cells: [
              FormGridCell(
                span: 3,
                child: _floatingField(
                  label: mrpLabel,
                  child: TextField(
                    controller: mrpController,
                    style: saleFieldTextStyle,
                    decoration: buildFormControlDecoration(labelText: mrpLabel),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: _priceFormatters,
                    onChanged: (v) =>
                        onMrpChanged(parseIndianItemPriceInput(v)),
                  ),
                ),
              ),
              if (showMrpSaleDiscount)
                FormGridCell(
                  span: 3,
                  child: _percentageDiscountField(
                    label: _mrpSaleDiscountLabel,
                    controller: mrpSaleDiscountController,
                    value: mrpSaleDiscount,
                    kind: mrpSaleDiscountKind,
                    onChanged: onMrpSaleDiscountChanged,
                    onKindChanged: onMrpSaleDiscountKindChanged,
                  ),
                ),
              if (showMrpWholesaleDiscount)
                FormGridCell(
                  span: 3,
                  child: _percentageDiscountField(
                    label: _mrpWholesaleDiscountLabel,
                    controller: mrpWholesaleDiscountController,
                    value: mrpWholesaleDiscount,
                    kind: mrpWholesaleDiscountKind,
                    onChanged: onMrpWholesaleDiscountChanged,
                    onKindChanged: onMrpWholesaleDiscountKindChanged,
                  ),
                ),
            ],
          ),
          if (showCalculateTaxBasedOnMrp) ...[
            const SizedBox(height: 8),
            ItemSettingsVyaparCheckboxRow(
              label: 'Calculate Tax based on MRP',
              value: calculateTaxBasedOnMrp,
              infoKey: ItemSettingsInfoKey.calculateTaxBasedOnMrp,
              onChanged: onCalculateTaxBasedOnMrpChanged == null
                  ? null
                  : (value) => onCalculateTaxBasedOnMrpChanged!(value ?? false),
            ),
          ],
          _amountInWords(mrpAmount),
        ],
      ),
    );
  }

  /// Width of the Taxes card when it sits beside Sale Price (services).
  static const _serviceTaxCardWidth = 320.0;

  Widget _buildSalePriceSection() {
    return FormSection(
      title: 'Sale Price',
      padding: _cardPadding,
      hugWidth: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FormGrid(
            rowGap: 12,
            hugWidth: true,
            cells: [
              FormGridCell(
                span: 3,
                child: _priceField(
                  controller: salePriceController,
                  label: 'Sale Price',
                  onChanged: onSalePriceChanged,
                  taxMode: salePriceTaxMode,
                  onTaxModeChanged: onSalePriceTaxModeChanged,
                ),
              ),
              if (showSalePriceDiscount)
                FormGridCell(
                  span: 3,
                  child: _percentageDiscountField(
                    label: 'Disc. On Sale Price...',
                    controller: salePriceDiscountController,
                    value: salePriceDiscount,
                    kind: salePriceDiscountKind,
                    onChanged: onSalePriceDiscountChanged,
                    onKindChanged: onSalePriceDiscountKindChanged,
                  ),
                ),
            ],
          ),
          _amountInWords(salePriceAmount),
          if (wholesalePriceEnabled && !showWholesaleSection) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: onAddWholesale,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    '+ Add Wholesale Price',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWholesaleSection() {
    return FormSection(
      title: 'Wholesale Price',
      padding: _cardPadding,
      hugWidth: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FormGrid(
            rowGap: 12,
            hugWidth: true,
            cells: [
              FormGridCell(
                span: 3,
                child: _priceField(
                  controller: wholesalePriceController,
                  label: 'Wholesale Price',
                  onChanged: onWholesalePriceChanged,
                  taxMode: wholesalePriceTaxMode,
                  onTaxModeChanged: onWholesalePriceTaxModeChanged,
                ),
              ),
              FormGridCell(
                span: 3,
                child: _floatingField(
                  label: 'Minimum Wholesale Qty',
                  child: TextField(
                    controller: minWholesaleQtyController,
                    style: saleFieldTextStyle,
                    decoration: buildFormControlDecoration(
                      labelText: 'Minimum Wholesale Qty',
                      suffix: ItemQtyUnitSuffix(
                        unitOptions: minWholesaleQtyUnitOptions,
                        selectedUnitId: minWholesaleQtyUnitId,
                        fallbackBaseUnitId: baseUnitId,
                        onUnitSelected: onMinWholesaleQtyUnitChanged,
                      ),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: _qtyFormatters,
                    onChanged: (v) =>
                        onMinWholesaleQtyChanged(double.tryParse(v) ?? 0),
                  ),
                ),
              ),
            ],
          ),
          _amountInWords(wholesalePriceAmount),
        ],
      ),
    );
  }

  Widget _buildTaxesSection() {
    return FormSection(
      title: 'Taxes',
      padding: _cardPadding,
      child: _floatingField(
        label: 'Tax Rate',
        child: InputDecorator(
          isEmpty: taxRate.isEmpty,
          decoration: buildFormControlDecoration(labelText: 'Tax Rate'),
          child: GstTaxRateSelectDropdown(
            borderless: true,
            triggerHeight: saleFieldHeight - 20,
            value: taxRate,
            onSelected: onTaxRateChanged,
          ),
        ),
      ),
    );
  }

  Widget _buildPurchaseAndTaxesRow() {
    final purchaseSection = FormSection(
      title: 'Purchase Price',
      padding: _cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _priceField(
            controller: purchasePriceController,
            label: 'Purchase Price',
            onChanged: onPurchasePriceChanged,
            taxMode: purchasePriceTaxMode,
            onTaxModeChanged: onPurchasePriceTaxModeChanged,
          ),
          _amountInWords(purchasePriceAmount),
        ],
      ),
    );

    final taxesSection = _buildTaxesSection();

    if (isService) {
      return showTaxRate ? taxesSection : const SizedBox.shrink();
    }

    final cells = <FormGridCell>[
      FormGridCell(span: 3, child: purchaseSection),
      if (showTaxRate) FormGridCell(span: 3, child: taxesSection),
    ];
    if (cells.isEmpty) return const SizedBox.shrink();

    return FormGrid(rowGap: 12, cells: cells);
  }

  Widget? _buildAdditionalCessRow() {
    if (!showAdditionalCess ||
        additionalCessController == null ||
        onAdditionalCessChanged == null) {
      return null;
    }
    return FormSection(
      title: 'Additional Cess',
      padding: _cardPadding,
      child: _floatingField(
        label: 'Additional Cess (%)',
        child: TextField(
          controller: additionalCessController!,
          style: saleFieldTextStyle,
          decoration: buildFormControlDecoration(
            labelText: 'Additional Cess (%)',
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: _qtyFormatters,
          onChanged: (v) => onAdditionalCessChanged!(double.tryParse(v) ?? 0),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cessSection = _buildAdditionalCessRow();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showMrp) ...[
          _buildMrpSection(),
          const SizedBox(height: 12),
        ],
        if (isService && showTaxRate) ...[
          // A service has no purchase price, so Taxes sits beside Sale Price
          // instead of below it, which keeps the tab from needing a scroll.
          // It stays there when Wholesale opens: that section goes below.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSalePriceSection(),
              const SizedBox(width: 12),
              SizedBox(
                width: _serviceTaxCardWidth,
                child: _buildTaxesSection(),
              ),
            ],
          ),
          if (showWholesaleSection) ...[
            const SizedBox(height: 12),
            _buildWholesaleSection(),
          ],
        ] else ...[
          _buildSalePriceSection(),
          if (showWholesaleSection) ...[
            const SizedBox(height: 12),
            _buildWholesaleSection(),
          ],
          const SizedBox(height: 12),
          _buildPurchaseAndTaxesRow(),
        ],
        if (cessSection != null) ...[
          const SizedBox(height: 12),
          cessSection,
        ],
      ],
    );
  }
}
