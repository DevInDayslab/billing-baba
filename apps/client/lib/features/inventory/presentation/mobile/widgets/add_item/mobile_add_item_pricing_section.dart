import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/item_settings_info_catalog.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_vyapar_form_widgets.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_gst_tax_rate_field.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_field.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_theme.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_tier_pricing_section.dart';
import 'package:billing_baba/features/inventory/presentation/shared/price_amount_in_words_hint.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_discount.dart';
import 'package:billing_baba/features/inventory/presentation/widgets/item_qty_unit_suffix.dart';
import 'package:billing_baba/features/inventory/utils/item_quantity_input.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Vyapar-style pricing tab for mobile Add Item.
class MobileAddItemPricingSection extends StatelessWidget {
  const MobileAddItemPricingSection({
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
    required this.baseUnitId,
    required this.purchasePriceController,
    required this.purchasePriceTaxMode,
    required this.onPurchasePriceChanged,
    required this.onPurchasePriceTaxModeChanged,
    required this.taxRate,
    required this.onTaxRateChanged,
    required this.showWholesaleSection,
    required this.onAddWholesale,
    this.showWholesalePrice = false,
    this.showTierPricing = false,
    this.tierPrices = const [],
    this.apiTierLabels = const {},
    this.priceControllerFor,
    this.onUpdateTierPrice,
    this.showPriceAmountInWords = true,
    this.mrpAmount = 0,
    this.salePriceAmount = 0,
    this.wholesalePriceAmount = 0,
    this.purchasePriceAmount = 0,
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
    this.quantityDecimalPlaces = 2,
    super.key,
  });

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
  final bool showTaxMode;
  final bool showAdditionalCess;
  final TextEditingController? additionalCessController;
  final ValueChanged<double>? onAdditionalCessChanged;
  final bool showWholesaleSection;
  final VoidCallback onAddWholesale;
  final bool showPriceAmountInWords;
  final double mrpAmount;
  final double salePriceAmount;
  final double wholesalePriceAmount;
  final double purchasePriceAmount;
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
  final String? baseUnitId;
  final TextEditingController purchasePriceController;
  final PriceTaxMode purchasePriceTaxMode;
  final ValueChanged<double> onPurchasePriceChanged;
  final ValueChanged<PriceTaxMode> onPurchasePriceTaxModeChanged;
  final String taxRate;
  final ValueChanged<String> onTaxRateChanged;
  final bool showWholesalePrice;
  final bool showTierPricing;
  final List<ItemTierPriceRow> tierPrices;
  final Map<String, String> apiTierLabels;
  final TextEditingController Function(String id, String initial)?
  priceControllerFor;
  final void Function(String id, {String? tierKey, double? price})?
  onUpdateTierPrice;

  final int quantityDecimalPlaces;

  static const List<TextInputFormatter> _priceFormatters = [
    indianItemPriceInputFormatter,
  ];

  List<TextInputFormatter> get _qtyFormatters => [
    ItemQuantityInput.formatter(quantityDecimalPlaces),
  ];

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showMrp) ...[
            MobileAddItemTheme.sectionBandDivider(),
            MobileAddItemTheme.sectionHeader(mrpLabel),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MobileAddItemTheme.horizontalPadding,
              ),
              child: Column(
                children: [
                  MobileAddItemField(
                    controller: mrpController,
                    label: mrpLabel,
                    hint: mrpLabel,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: _priceFormatters,
                    onChanged: (v) =>
                        onMrpChanged(parseIndianItemPriceInput(v)),
                  ),
                  PriceAmountInWordsHint(
                    amount: mrpAmount,
                    enabled: showPriceAmountInWords,
                  ),
                  if (showMrpSaleDiscount) ...[
                    const SizedBox(height: MobileAddItemTheme.fieldSpacing),
                    MobileAddItemField(
                      controller: mrpSaleDiscountController,
                      label: 'MRP Sale Disc.',
                      hint: 'MRP Sale Disc.',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (v) =>
                          onMrpSaleDiscountChanged(double.tryParse(v) ?? 0),
                      hasError:
                          ItemPricingDiscount.percentageOverMaxError(
                            kind: mrpSaleDiscountKind,
                            value: mrpSaleDiscount,
                          ) !=
                          null,
                      errorText: ItemPricingDiscount.percentageOverMaxError(
                        kind: mrpSaleDiscountKind,
                        value: mrpSaleDiscount,
                      ),
                      suffix: _DiscountTypeChip(
                        kind: mrpSaleDiscountKind,
                        onChanged: onMrpSaleDiscountKindChanged,
                      ),
                    ),
                  ],
                  if (showMrpWholesaleDiscount) ...[
                    const SizedBox(height: MobileAddItemTheme.fieldSpacing),
                    MobileAddItemField(
                      controller: mrpWholesaleDiscountController,
                      label: 'MRP Wholesale Disc.',
                      hint: 'MRP Wholesale Disc.',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (v) => onMrpWholesaleDiscountChanged(
                        double.tryParse(v) ?? 0,
                      ),
                      hasError:
                          ItemPricingDiscount.percentageOverMaxError(
                            kind: mrpWholesaleDiscountKind,
                            value: mrpWholesaleDiscount,
                          ) !=
                          null,
                      errorText: ItemPricingDiscount.percentageOverMaxError(
                        kind: mrpWholesaleDiscountKind,
                        value: mrpWholesaleDiscount,
                      ),
                      suffix: _DiscountTypeChip(
                        kind: mrpWholesaleDiscountKind,
                        onChanged: onMrpWholesaleDiscountKindChanged,
                      ),
                    ),
                  ],
                  if (showCalculateTaxBasedOnMrp) ...[
                    const SizedBox(height: MobileAddItemTheme.fieldSpacing),
                    ItemSettingsVyaparCheckboxRow(
                      label: 'Calculate Tax based on MRP',
                      value: calculateTaxBasedOnMrp,
                      infoKey: ItemSettingsInfoKey.calculateTaxBasedOnMrp,
                      onChanged: onCalculateTaxBasedOnMrpChanged == null
                          ? null
                          : (value) => onCalculateTaxBasedOnMrpChanged!(
                              value ?? false,
                            ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          MobileAddItemTheme.sectionBandDivider(),
          MobileAddItemTheme.sectionHeader('Sale Price'),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MobileAddItemTheme.horizontalPadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MobileAddItemField(
                  controller: salePriceController,
                  label: 'Sale Price',
                  hint: 'Sale Price',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: _priceFormatters,
                  onChanged: (v) =>
                      onSalePriceChanged(parseIndianItemPriceInput(v)),
                  suffix: showTaxMode
                    ? _TaxModeChip(
                        mode: salePriceTaxMode,
                        onChanged: onSalePriceTaxModeChanged,
                      )
                    : null,
                ),
                PriceAmountInWordsHint(
                  amount: salePriceAmount,
                  enabled: showPriceAmountInWords,
                ),
                if (showSalePriceDiscount) ...[
                  const SizedBox(height: MobileAddItemTheme.fieldSpacing),
                  MobileAddItemField(
                    controller: salePriceDiscountController,
                    label: 'Disc. On Sale Price...',
                    hint: 'Disc. On Sale Price...',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (v) =>
                        onSalePriceDiscountChanged(double.tryParse(v) ?? 0),
                    hasError:
                        ItemPricingDiscount.percentageOverMaxError(
                          kind: salePriceDiscountKind,
                          value: salePriceDiscount,
                        ) !=
                        null,
                    errorText: ItemPricingDiscount.percentageOverMaxError(
                      kind: salePriceDiscountKind,
                      value: salePriceDiscount,
                    ),
                    suffix: _DiscountTypeChip(
                      kind: salePriceDiscountKind,
                      onChanged: onSalePriceDiscountKindChanged,
                    ),
                  ),
                ],
                if (showWholesaleSection) ...[
                  const SizedBox(height: 8),
                  MobileAddItemField(
                    controller: wholesalePriceController,
                    label: 'Wholesale Price',
                    hint: 'Wholesale Price',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: _priceFormatters,
                    onChanged: (v) => onWholesalePriceChanged(
                      parseIndianItemPriceInput(v),
                    ),
                    suffix: showTaxMode
                      ? _TaxModeChip(
                          mode: wholesalePriceTaxMode,
                          onChanged: onWholesalePriceTaxModeChanged,
                        )
                      : null,
                  ),
                  PriceAmountInWordsHint(
                    amount: wholesalePriceAmount,
                    enabled: showPriceAmountInWords,
                  ),
                  const SizedBox(height: MobileAddItemTheme.fieldSpacing),
                  MobileAddItemField(
                    controller: minWholesaleQtyController,
                    label: 'Minimum Wholesale Qty',
                    hint: 'Minimum Wholesale Qty',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: _qtyFormatters,
                    suffix: ItemQtyUnitSuffix(
                      unitOptions: minWholesaleQtyUnitOptions,
                      selectedUnitId: minWholesaleQtyUnitId,
                      fallbackBaseUnitId: baseUnitId,
                      onUnitSelected: onMinWholesaleQtyUnitChanged,
                    ),
                    onChanged: (v) =>
                        onMinWholesaleQtyChanged(double.tryParse(v) ?? 0),
                  ),
                ] else if (showWholesalePrice) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: onAddWholesale,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        '+ Add Wholesale Price',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!isService) ...[
            MobileAddItemTheme.sectionBandDivider(),
            MobileAddItemTheme.sectionHeader('Purchase Price'),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MobileAddItemTheme.horizontalPadding,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MobileAddItemField(
                    controller: purchasePriceController,
                    label: 'Purchase Price',
                    hint: 'Purchase Price',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: _priceFormatters,
                    onChanged: (v) =>
                        onPurchasePriceChanged(parseIndianItemPriceInput(v)),
                    suffix: showTaxMode
                      ? _TaxModeChip(
                          mode: purchasePriceTaxMode,
                          onChanged: onPurchasePriceTaxModeChanged,
                        )
                      : null,
                  ),
                  PriceAmountInWordsHint(
                    amount: purchasePriceAmount,
                    enabled: showPriceAmountInWords,
                  ),
                ],
              ),
            ),
          ],
          if (showTaxRate) ...[
            MobileAddItemTheme.sectionBandDivider(),
            MobileAddItemTheme.sectionHeader('Taxes'),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MobileAddItemTheme.horizontalPadding,
                0,
                MobileAddItemTheme.horizontalPadding,
                16,
              ),
              child: MobileGstTaxRateField(
                value: taxRate,
                onSelected: onTaxRateChanged,
              ),
            ),
          ],
          if (showAdditionalCess &&
              additionalCessController != null &&
              onAdditionalCessChanged != null) ...[
            MobileAddItemTheme.sectionBandDivider(),
            MobileAddItemTheme.sectionHeader('Additional Cess'),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MobileAddItemTheme.horizontalPadding,
                0,
                MobileAddItemTheme.horizontalPadding,
                16,
              ),
              child: MobileAddItemField(
                controller: additionalCessController!,
                label: 'Additional Cess (%)',
                hint: 'Additional Cess (%)',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (v) =>
                    onAdditionalCessChanged!(double.tryParse(v) ?? 0),
              ),
            ),
          ],
          if (showTierPricing &&
              priceControllerFor != null &&
              onUpdateTierPrice != null)
            MobileTierPricingSection(
              tierPrices: tierPrices,
              apiTierLabels: apiTierLabels,
              priceControllerFor: priceControllerFor!,
              onUpdateTierPrice: onUpdateTierPrice!,
              taxMode: showTaxMode ? salePriceTaxMode : null,
            ),
        ],
      ),
    );
  }
}

class _DiscountTypeChip extends StatelessWidget {
  const _DiscountTypeChip({
    required this.kind,
    required this.onChanged,
  });

  final PriceDiscountKind kind;
  final ValueChanged<PriceDiscountKind> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = ItemPricingDiscount.labelForKind(kind);

    return PopupMenuButton<PriceDiscountKind>(
      initialValue: kind,
      onSelected: onChanged,
      offset: const Offset(0, 36),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFF0F0F0),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 2),
            const Icon(LucideIcons.chevronDown, size: 18),
          ],
        ),
      ),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: PriceDiscountKind.percentage,
          child: Text(
            ItemPricingDiscount.labelForKind(PriceDiscountKind.percentage),
          ),
        ),
        PopupMenuItem(
          value: PriceDiscountKind.amount,
          child: Text(
            ItemPricingDiscount.labelForKind(PriceDiscountKind.amount),
          ),
        ),
      ],
    );
  }
}

class _TaxModeChip extends StatelessWidget {
  const _TaxModeChip({
    required this.mode,
    required this.onChanged,
  });

  final PriceTaxMode mode;
  final ValueChanged<PriceTaxMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = priceTaxModeLabel(mode);

    return PopupMenuButton<PriceTaxMode>(
      initialValue: mode,
      onSelected: onChanged,
      offset: const Offset(0, 36),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFF0F0F0),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 2),
            const Icon(LucideIcons.chevronDown, size: 18),
          ],
        ),
      ),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: PriceTaxMode.withoutTax,
          child: Text(priceTaxModeLabel(PriceTaxMode.withoutTax)),
        ),
        PopupMenuItem(
          value: PriceTaxMode.withTax,
          child: Text(priceTaxModeLabel(PriceTaxMode.withTax)),
        ),
      ],
    );
  }
}
