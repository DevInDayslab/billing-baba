import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/item_settings_info_catalog.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_vyapar_form_widgets.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/presentation/shared/price_amount_in_words_hint.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_discount.dart';
import 'package:billing_baba/features/inventory/utils/min_wholesale_qty_units.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_generic_select_dropdown.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:billing_baba/shared/widgets/gst_tax_rate_select_dropdown.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Pricing tab — Sale Price, Purchase Price, and Taxes (Vyapar-style layout).
class PricingSection extends StatelessWidget {
  const PricingSection({
    required this.isService,
    required this.mrpController,
    required this.onMrpChanged,
    required this.mrpSaleDiscountController,
    required this.onMrpSaleDiscountChanged,
    required this.mrpSaleDiscountKind,
    required this.onMrpSaleDiscountKindChanged,
    required this.mrpWholesaleDiscountController,
    required this.onMrpWholesaleDiscountChanged,
    required this.mrpWholesaleDiscountKind,
    required this.onMrpWholesaleDiscountKindChanged,
    required this.salePriceController,
    required this.salePriceTaxMode,
    required this.onSalePriceChanged,
    required this.onSalePriceTaxModeChanged,
    required this.salePriceDiscountController,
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
  final bool showAdditionalCess;
  final TextEditingController? additionalCessController;
  final ValueChanged<double>? onAdditionalCessChanged;
  final bool wholesalePriceEnabled;
  final bool showWholesaleSection;
  final VoidCallback onAddWholesale;
  final TextEditingController mrpController;
  final ValueChanged<double> onMrpChanged;
  final TextEditingController mrpSaleDiscountController;
  final ValueChanged<double> onMrpSaleDiscountChanged;
  final PriceDiscountKind mrpSaleDiscountKind;
  final ValueChanged<PriceDiscountKind> onMrpSaleDiscountKindChanged;
  final TextEditingController mrpWholesaleDiscountController;
  final ValueChanged<double> onMrpWholesaleDiscountChanged;
  final PriceDiscountKind mrpWholesaleDiscountKind;
  final ValueChanged<PriceDiscountKind> onMrpWholesaleDiscountKindChanged;
  final TextEditingController salePriceController;
  final PriceTaxMode salePriceTaxMode;
  final ValueChanged<double> onSalePriceChanged;
  final ValueChanged<PriceTaxMode> onSalePriceTaxModeChanged;
  final TextEditingController salePriceDiscountController;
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
  }) {
    return buildFormControlDecoration(
      labelText: labelText,
      suffixIcon: suffixIcon,
      suffixIconConstraints: trailingSelectWidth == null
          ? null
          : _trailingSelectConstraints(trailingSelectWidth),
    );
  }

  Widget _floatingField({
    required String label,
    required Widget child,
  }) {
    return AppFormField(
      label: label,
      floatingLabel: true,
      child: child,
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
          value: label,
          options: ItemPricingDiscount.discountKindLabels,
          onSelected: (v) => onChanged(ItemPricingDiscount.kindFromLabel(v)),
        ),
      ),
    );
  }

  static const double _discountKindSuffixWidth = 108;
  static const double _taxModeSuffixWidth = 112;
  static const double _minWholesaleUnitSuffixWidth = 88;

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
          value: priceTaxModeLabel(value),
          options: _taxModeOptions,
          onSelected: (v) => _onTaxMode(v, onChanged),
        ),
      ),
    );
  }

  Widget? _minWholesaleQtyUnitSuffix({required String? baseUnitId}) {
    final options = minWholesaleQtyUnitOptions;
    if (options.isEmpty) return null;

    final selectedShortName = minWholesaleQtyUnitShortName(
      options: options,
      selectedUnitId: minWholesaleQtyUnitId,
      fallbackBaseUnitId: baseUnitId,
    );
    if (selectedShortName == null) return null;

    if (options.length == 1) {
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Text(
          selectedShortName,
          style: saleFieldTextStyle.copyWith(
            color: Colors.grey.shade600,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerRight,
      child: SizedBox(
        width: _minWholesaleUnitSuffixWidth,
        child: SaleGenericSelectDropdown(
          borderless: true,
          compact: true,
          triggerHeight: saleFieldHeight - 20,
          value: selectedShortName,
          options: options.map((unit) => unit.shortName).toList(),
          onSelected: (shortName) {
            final unit = options.firstWhereOrNull(
              (entry) => entry.shortName == shortName,
            );
            if (unit != null) {
              onMinWholesaleQtyUnitChanged(unit.id);
            }
          },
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
          trailingSelectWidth: _taxModeSuffixWidth,
          suffixIcon: _taxModeSuffix(value: taxMode, onChanged: onTaxModeChanged),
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
                  child: _floatingField(
                    label: 'Disc. On MRP For Sale',
                    child: TextField(
                      controller: mrpSaleDiscountController,
                      style: saleFieldTextStyle,
                      decoration: _controlDecoration(
                        labelText: 'Disc. On MRP For Sale',
                        trailingSelectWidth: _discountKindSuffixWidth,
                        suffixIcon: _discountKindSuffix(
                          value: mrpSaleDiscountKind,
                          onChanged: onMrpSaleDiscountKindChanged,
                        ),
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: _qtyFormatters,
                      onChanged: (v) =>
                          onMrpSaleDiscountChanged(double.tryParse(v) ?? 0),
                    ),
                  ),
                ),
              if (showMrpWholesaleDiscount)
                FormGridCell(
                  span: 3,
                  child: _floatingField(
                    label: 'Disc. On MRP For Wholesale',
                    child: TextField(
                      controller: mrpWholesaleDiscountController,
                      style: saleFieldTextStyle,
                      decoration: _controlDecoration(
                        labelText: 'Disc. On MRP For Wholesale',
                        trailingSelectWidth: _discountKindSuffixWidth,
                        suffixIcon: _discountKindSuffix(
                          value: mrpWholesaleDiscountKind,
                          onChanged: onMrpWholesaleDiscountKindChanged,
                        ),
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: _qtyFormatters,
                      onChanged: (v) => onMrpWholesaleDiscountChanged(
                        double.tryParse(v) ?? 0,
                      ),
                    ),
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
                  : (value) =>
                      onCalculateTaxBasedOnMrpChanged!(value ?? false),
            ),
          ],
          _amountInWords(mrpAmount),
        ],
      ),
    );
  }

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
                  child: _floatingField(
                    label: 'Disc. On Sale Price...',
                    child: TextField(
                      controller: salePriceDiscountController,
                      style: saleFieldTextStyle,
                      decoration: _controlDecoration(
                        labelText: 'Disc. On Sale Price...',
                        trailingSelectWidth: _discountKindSuffixWidth,
                        suffixIcon: _discountKindSuffix(
                          value: salePriceDiscountKind,
                          onChanged: onSalePriceDiscountKindChanged,
                        ),
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: _qtyFormatters,
                      onChanged: (v) =>
                          onSalePriceDiscountChanged(double.tryParse(v) ?? 0),
                    ),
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
                child: Builder(
                  builder: (context) {
                    final unitSuffix = _minWholesaleQtyUnitSuffix(
                      baseUnitId: baseUnitId,
                    );
                    return _floatingField(
                      label: 'Minimum Wholesale Qty',
                      child: TextField(
                        controller: minWholesaleQtyController,
                        style: saleFieldTextStyle,
                        decoration: buildFormControlDecoration(
                          labelText: 'Minimum Wholesale Qty',
                          suffixIcon: unitSuffix,
                          suffixIconConstraints:
                              unitSuffix != null &&
                                  minWholesaleQtyUnitOptions.length > 1
                              ? _trailingSelectConstraints(
                                  _minWholesaleUnitSuffixWidth,
                                )
                              : null,
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: _qtyFormatters,
                        onChanged: (v) =>
                            onMinWholesaleQtyChanged(double.tryParse(v) ?? 0),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          _amountInWords(wholesalePriceAmount),
        ],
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

    final taxesSection = FormSection(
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
        _buildSalePriceSection(),
        if (showWholesaleSection) ...[
          const SizedBox(height: 12),
          _buildWholesaleSection(),
        ],
        const SizedBox(height: 12),
        _buildPurchaseAndTaxesRow(),
        if (cessSection != null) ...[
          const SizedBox(height: 12),
          cessSection,
        ],
      ],
    );
  }
}
